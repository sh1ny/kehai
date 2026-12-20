/// The `ask` tool and the answerer channel that permission prompts share.
library;

import 'dart:async';
import 'dart:convert';

import '../provider/provider.dart';
import '../results/composer.dart';
import 'tool.dart';

/// What a [PromptItem] asks for.
enum PromptKind {
  /// A question the model asked with the `ask` tool.
  question,

  /// A request to allow or deny a tool call.
  permission,
}

/// One question or permission prompt delivered to the answerer.
final class PromptItem {
  /// Creates an item for the call keyed [key].
  const PromptItem({
    required this.key,
    required this.kind,
    required this.tool,
    required this.input,
    this.agent,
    this.choices,
    this.allowText,
    this.grant,
  });

  /// The call key; the answerer replies by it.
  final String key;

  /// Whether this is a question or a permission prompt.
  final PromptKind kind;

  /// The tool the call belongs to.
  final String tool;

  /// The validated arguments of the call.
  final Map<String, Object?> input;

  /// For a prompt relayed from a child engine, `{role, job}` of the agent
  /// that asks (design D10); null for the engine's own prompts.
  final Map<String, String>? agent;

  /// The answers the engine accepts, in display order; set by
  /// [PromptChannel.open] as it delivers the item.
  final List<String>? choices;

  /// For a question, whether it accepts typed text; null for a permission
  /// prompt.
  final bool? allowText;

  /// For a permission prompt that offers `allow-session`, the grant it would
  /// make: `{kind: prefix, argv, proposed, program, directory}` or `{kind:
  /// path, tool, path}`, with `table: full` when no slot was free.
  final Map<String, Object?>? grant;

  /// The item as `{key, kind, tool, input}`, with `agent`, `choices`,
  /// `allow_text` and `grant` when it has them.
  Map<String, Object?> toJson() => {
    'key': key,
    'kind': kind.name,
    'tool': tool,
    'input': input,
    'agent': ?agent,
    'choices': ?choices,
    'allow_text': ?allowText,
    'grant': ?grant,
  };

  PromptItem _delivered(List<String> choices, bool acceptText) => PromptItem(
    key: key,
    kind: kind,
    tool: tool,
    input: input,
    agent: agent,
    choices: List.unmodifiable(choices),
    allowText: kind == PromptKind.question ? acceptText : null,
    grant: grant,
  );
}

/// An accepted reply: the answer and, for a session grant over a command,
/// the number of words it covers.
typedef PromptReply = ({String text, int? prefix});

/// Checks a reply that is one of the prompt's choices; returns the refusal
/// text, or null to accept it.
typedef ReplyCheck = String? Function(String text, int? prefix);

/// The user-facing end of the channel: where questions and prompts arrive.
///
/// The answerer replies through [PromptChannel.reply] by call key. This
/// change ships test answerers only; the terminal client wires one later.
abstract interface class Answerer {
  /// Shows [item] to the user.
  void prompt(PromptItem item);

  /// Tells the user the prompt for [key] is no longer open.
  void withdraw(String key);
}

/// Where a tool's ephemeral progress goes (design D13).
///
/// An [Answerer] that also implements it receives the progress of the tools
/// running under its runtime; one that does not drops it.
abstract interface class ProgressSink {
  /// Shows one progress line of [kind].
  void progress(String kind, String delta);
}

/// The open prompts of one runtime and the one attached answerer.
///
/// Each item goes to at most one answerer. A reply that does not fit is
/// refused and the prompt stays open; a prompt ends when it is answered,
/// withdrawn by its call's cancel token, or [withdraw]n by the runtime.
final class PromptChannel {
  /// Creates a channel; without an [answerer] the session is headless.
  PromptChannel([this.answerer]);

  /// The attached answerer, or null when headless.
  final Answerer? answerer;

  final Map<String, _Open> _open = {};
  final Map<String, String> _closed = {};

  /// Whether an answerer is attached.
  bool get hasAnswerer => answerer != null;

  /// The keys of the prompts waiting for a reply.
  Iterable<String> get openKeys => List.unmodifiable(_open.keys);

  /// Delivers [item] to the answerer and waits for an accepted reply.
  ///
  /// A reply is accepted when it is one of [choices], or any text when
  /// [acceptText] is true. Returns the accepted reply, or null when the prompt
  /// was withdrawn first; [cancel] withdraws it. Throws a [StateError] when no
  /// answerer is attached or the key is already open.
  Future<String?> open(
    PromptItem item,
    CancelToken cancel, {
    List<String> choices = const [],
    bool acceptText = false,
  }) async => (await openChecked(
    item,
    cancel,
    choices: choices,
    acceptText: acceptText,
  ))?.text;

  /// Delivers [item] as [open] does and waits for an accepted reply with its
  /// word count.
  ///
  /// A reply that is one of [choices] is also passed to [check], whose
  /// refusal keeps the prompt open. A word count is kept only for a
  /// permission prompt; a question's reply keeps its question meaning.
  Future<PromptReply?> openChecked(
    PromptItem item,
    CancelToken cancel, {
    List<String> choices = const [],
    bool acceptText = false,
    ReplyCheck? check,
  }) {
    final target = answerer;
    if (target == null) throw StateError('no answerer is attached');
    if (_open.containsKey(item.key)) {
      throw StateError('prompt ${item.key} is already open');
    }
    if (cancel.isCancelled) return Future.value();
    final open = _Open(choices, acceptText, check, item.kind);
    open.detach = cancel.listen(() => withdraw(item.key));
    _open[item.key] = open;
    target.prompt(item._delivered(choices, acceptText));
    return open.reply.future;
  }

  /// Offers the reply [answer] for the prompt [key], with the word count
  /// [prefix] of a session grant over a command.
  ///
  /// Returns null when it was accepted and ended the prompt, or the refusal
  /// text; a refused prompt stays open.
  String? reply(String key, String answer, {int? prefix}) {
    final open = _open[key];
    if (open == null) {
      return switch (_closed[key]) {
        'withdrawn' => 'question withdrawn',
        'answered' => 'question already answered',
        _ => 'no open question $key',
      };
    }
    final chosen = open.choices.contains(answer);
    if (!open.acceptText && !chosen) {
      return 'answer must be one of: ${open.choices.join(', ')}';
    }
    final permission = open.kind == PromptKind.permission;
    if (chosen && permission) {
      final refusal = open.check?.call(answer, prefix);
      if (refusal != null) return refusal;
    }
    _end(
      key,
      'answered',
    ).reply.complete((text: answer, prefix: permission ? prefix : null));
    return null;
  }

  /// Withdraws the prompt [key], telling the answerer. No-op when not open.
  void withdraw(String key) {
    if (!_open.containsKey(key)) return;
    _end(key, 'withdrawn').reply.complete();
    answerer?.withdraw(key);
  }

  _Open _end(String key, String how) {
    final open = _open.remove(key)!;
    open.detach();
    _closed[key] = how;
    return open;
  }
}

final class _Open {
  _Open(this.choices, this.acceptText, this.check, this.kind);

  final List<String> choices;
  final bool acceptText;
  final ReplyCheck? check;
  final PromptKind kind;
  final Completer<PromptReply?> reply = Completer<PromptReply?>();
  void Function() detach = () {};
}

/// The cross-field rules of the `ask` arguments that the schema cannot say.
///
/// Free text may be disallowed only when there are choices to pick from.
List<String> askRules(Map<String, Object?> input) {
  final choices = input['choices'];
  final none = choices is! List<Object?> || choices.isEmpty;
  if (none && input['allow_text'] == false) {
    return const ['allow_text: must be true when there are no choices'];
  }
  return const [];
}

/// The `ask` tool: asks the user through the answerer and returns the answer
/// as `{"choice":...}` or `{"text":...}`.
final class AskTool implements Tool {
  /// Creates the tool.
  const AskTool();

  @override
  Future<ToolOutcome> run(
    ToolContext context,
    Map<String, Object?> input,
  ) async {
    final prompts = context.prompts;
    if (prompts == null || !prompts.hasAnswerer) {
      await context.output.writeText('no user attached');
      return const ToolOutcome(
        status: ResultStatus.error,
        summary: 'no user attached',
      );
    }
    final choices = [
      for (final c in (input['choices'] as List<Object?>? ?? const []))
        c! as String,
    ];
    final allowText = input['allow_text'] as bool? ?? choices.isEmpty;
    final answer = await prompts.open(
      PromptItem(
        key: context.callKey,
        kind: PromptKind.question,
        tool: 'ask',
        input: input,
      ),
      context.cancel,
      choices: choices,
      acceptText: allowText,
    );
    if (answer == null) {
      return const ToolOutcome(
        status: ResultStatus.error,
        summary: 'question withdrawn',
        complete: false,
      );
    }
    final json = choices.contains(answer)
        ? {'choice': answer}
        : {'text': answer};
    await context.output.writeText(jsonEncode(json));
    return const ToolOutcome(summary: 'answered');
  }
}
