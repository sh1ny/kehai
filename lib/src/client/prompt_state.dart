/// The prompts the engine has opened and the client has not closed.
library;

import 'dart:collection';

/// An open prompt as the `prompt` event carries it.
final class OpenPrompt {
  /// Creates a prompt.
  const OpenPrompt({
    required this.key,
    required this.kind,
    required this.tool,
    required this.input,
    this.agent,
    this.choices,
    this.allowText,
    this.grant,
  });

  /// Reads a `prompt` event's `item`, or null when it is malformed.
  static OpenPrompt? fromJson(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final key = json['key'];
    final kind = json['kind'];
    final tool = json['tool'];
    final input = json['input'];
    if (key is! String || kind is! String || tool is! String) return null;
    return OpenPrompt(
      key: key,
      kind: kind,
      tool: tool,
      input: input is Map<String, Object?> ? input : const {},
      agent: switch (json['agent']) {
        {'role': final String role, 'job': final String job} => (
          role: role,
          job: job,
        ),
        _ => null,
      },
      choices: switch (json['choices']) {
        final List<Object?> list => [for (final c in list) '$c'],
        _ => null,
      },
      allowText: switch (json['allow_text']) {
        final bool allow => allow,
        _ => null,
      },
      grant: switch (json['grant']) {
        final Map<String, Object?> grant => grant,
        _ => null,
      },
    );
  }

  /// The call key; answers are sent by it.
  final String key;

  /// `permission` or `question`.
  final String kind;

  /// The tool the call belongs to.
  final String tool;

  /// The call's arguments.
  final Map<String, Object?> input;

  /// The child agent that asks, for a prompt relayed from one.
  final ({String role, String job})? agent;

  /// The answers the engine accepts, in display order, when the item names
  /// them.
  final List<String>? choices;

  /// For a question, whether it accepts typed text.
  final bool? allowText;

  /// The session grant an `allow-session` answer would make: `{kind:
  /// prefix, argv, proposed, program, directory}` or `{kind: path, tool,
  /// path}`, with `table: full` when no slot was free.
  final Map<String, Object?>? grant;
}

/// The active prompt and the ones waiting behind it.
///
/// An arrival never replaces the active prompt. At most one answer is in
/// flight, for the active key.
final class PromptState {
  final Queue<OpenPrompt> _pending = Queue();
  OpenPrompt? _active;
  String? _inFlight;

  /// The prompt input answers, or null.
  OpenPrompt? get active => _active;

  /// The key of the answer sent and not yet accepted or refused, or null.
  String? get inFlight => _inFlight;

  /// Whether the prompt [key] is active or waiting.
  bool contains(String key) =>
      _active?.key == key || _pending.any((p) => p.key == key);

  /// Opens [prompt]; returns whether it became the active one.
  bool offer(OpenPrompt prompt) {
    if (contains(prompt.key)) return false;
    if (_active == null) {
      _active = prompt;
      return true;
    }
    _pending.add(prompt);
    return false;
  }

  /// Marks an answer for the active prompt as sent.
  void markSent() => _inFlight = _active?.key;

  /// Marks the answer in flight as refused; the prompt stays active.
  void refused() => _inFlight = null;

  /// Replaces the active prompt with [prompt], a new revision of the same
  /// key; returns false when [prompt] is not the active key.
  bool reviseActive(OpenPrompt prompt) {
    if (_active?.key != prompt.key) return false;
    _active = prompt;
    return true;
  }

  /// Closes the prompt [key]; returns whether the active prompt changed.
  bool remove(String key) {
    if (_inFlight == key) _inFlight = null;
    if (_active?.key == key) {
      _active = _pending.isEmpty ? null : _pending.removeFirst();
      return true;
    }
    _pending.removeWhere((p) => p.key == key);
    return false;
  }
}
