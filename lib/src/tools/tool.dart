/// The seams between the tool runtime and the tools it runs.
///
/// A [Tool] streams its whole output into [ToolContext.output] and returns a
/// [ToolOutcome]; it never cuts, samples or drops bytes, because only the
/// central composer decides what the model sees. The runtime runs the stages
/// of a call in a fixed order: validate, then [CallStage] hooks (change
/// group 11), then the permission [CallStage] (group 5), then the tool.
library;

import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import '../config/user_config.dart';
import '../provider/provider.dart';
import '../jobs/supervisor.dart';
import '../permissions/grants.dart';
import '../results/composer.dart';
import '../results/descriptor.dart';
import '../shell/detect.dart';
import '../workspace/vcs_collector.dart' show VcsTrust;
import 'ask.dart';

/// What a tool reports when it finishes.
///
/// The output itself went to [ToolContext.output]; the outcome only says how
/// the call ended.
final class ToolOutcome {
  /// Creates an outcome with the envelope [status] and a one-line [summary].
  ///
  /// A tool that stopped before it produced everything it should (a budget
  /// ran out, say) passes `complete: false`.
  const ToolOutcome({
    this.status = ResultStatus.ok,
    required this.summary,
    this.complete = true,
    this.result,
    this.composed = false,
    this.failed = false,
    this.reason,
    this.policy,
    this.storage,
    this.notrunc = false,
    this.capacityTokens,
  });

  /// The envelope status of the call.
  final ResultStatus status;

  /// A result that is already stored, which the call answers with instead of
  /// the bytes written to [ToolContext.output] (the job supervisor stores a
  /// job's output itself). Whatever was written is stored as usual and not
  /// used.
  final ResultDescriptor? result;

  /// The summary shown in the envelope header.
  final String summary;

  /// Whether the stored output holds everything the tool meant to produce.
  final bool complete;

  /// Whether the bytes written are already the composer's text over another
  /// stored result (`read_more`, `search_result`). The runtime stores them
  /// and answers with them unchanged instead of composing them again.
  final bool composed;

  /// Whether the call itself failed (a job that could not launch, a refused
  /// 17th job) rather than ended with a result. The call node then settles
  /// `failed` instead of `settled`.
  final bool failed;

  /// Why a [failed] call failed, recorded as the node's `reason`; defaults to
  /// [summary].
  final String? reason;

  /// The composer policy for this answer, or `null` for the tool's default
  /// ([ResultPolicy.forTool]).
  final ResultPolicy? policy;

  /// Set when the output a tool relies on could not be stored (a job's spool,
  /// seal or publish failed). The call is then recorded `failed` with the
  /// storage reason and the accepted bytes, and no result.
  final JobStorageFailure? storage;

  /// Whether the answer is composed whole, with no line or per-line cut
  /// (the `skill` tool). A result over [capacityTokens] then settles `error`
  /// with the composer's message and nothing is cut.
  final bool notrunc;

  /// The tokens left in the context window for a [notrunc] answer, or null
  /// when unknown, in which case no capacity check is made.
  final int? capacityTokens;
}

/// Where a tool streams its output.
///
/// Every [write] completes once the result store took the chunk, so a tool is
/// never ahead of the disk by more than the chunk in hand. After the call is
/// cancelled or its storage failed, [isClosed] is true and writes do nothing.
abstract interface class ToolOutput {
  /// Whether the output no longer accepts bytes.
  bool get isClosed;

  /// Stores [bytes] whole and completes once they were taken.
  Future<void> write(List<int> bytes);

  /// Stores [text] as UTF-8.
  Future<void> writeText(String text);
}

/// The runtime-owned capability for one filesystem mutation.
///
/// [target] records the resolved absolute destination and temporary paths before
/// either changes. Returning `false` means the tool must not mutate.
/// [effect] records the SHA-256 of the exact bytes successfully written.
final class FileMutation {
  /// Creates a mutation capability from its target and effect callbacks.
  const FileMutation({required this.target, required this.effect});

  /// Records both resolved absolute paths before the filesystem changes.
  final Future<bool> Function(
    String resolvedAbsoluteTarget,
    String resolvedAbsoluteTemporary,
  )
  target;

  /// Records [sha256] for the exact bytes written successfully.
  final Future<void> Function(String sha256) effect;
}

/// What the runtime gives a tool for one call.
final class ToolContext {
  /// Creates the context of the call keyed [callKey].
  ToolContext({
    required this.callKey,
    required this.callId,
    required this.output,
    required this.cancel,
    required this.workspace,
    required this.config,
    this.prompts,
    this.kehaiHome,
    this.shell,
    this.jobs,
    this.permission,
    this.capacity,
    this.scratch,
    this.model,
    this.effort,
    this.mutation,
    this.grantStart,
    this.yolo = false,
    VcsTrust? vcsTrust,
  }) : vcsTrust = vcsTrust ?? VcsTrust.untrusted;

  /// Sends one ephemeral progress line of [kind] to the client, when the
  /// answerer takes progress; it is not recorded (design D13).
  void progress(String kind, String delta) {
    if (prompts?.answerer case final ProgressSink sink) {
      sink.progress(kind, delta);
    }
  }

  /// The model slug the parent engine runs, which an agent without a model of
  /// its own inherits; null when the context has none.
  final String? model;

  /// The immutable resolved effort inherited by child agents.
  ///
  /// Null selects provider default, independently of the loaded configuration.
  final String? effort;

  /// Whether the engine skips permission prompts (`--yolo`); a child agent
  /// then runs the same way.
  final bool yolo;

  /// The tokens left in the window after the step that made this call, or
  /// null when unknown; the function returns null for an unknown window.
  final int? Function()? capacity;

  /// The shell detected at attach, or null when the context has none.
  final ShellDetection? shell;

  /// The job supervisor, or null when the context has none.
  final JobSupervisor? jobs;

  /// The permission record the gate made for this call (`{'decision': ...,
  /// 'by': ...}`), or null when no gate recorded one.
  final Map<String, Object?>? permission;

  /// For a `bash` call allowed by a session grant or an `allow-session`
  /// answer, the argv, program and directory the decision checked; the call
  /// starts them directly and checks them again at launch.
  final CheckedStart? grantStart;

  /// The call-bound scratch capability, available only to scratch tools.
  final ScratchMutator? scratch;

  /// The call's node key, `c-<12 hex>`.
  final String callKey;

  /// The provider's call id.
  final String callId;

  /// Where the tool streams its output.
  final ToolOutput output;

  /// Cancelled when the turn is cancelled or the output can no longer be
  /// stored. A tool that sees it stops its producer and returns.
  final CancelToken cancel;

  /// The workspace root.
  final Directory workspace;

  /// The user configuration read at attach.
  final UserConfig config;

  /// Invocation-bound authority, denied unless explicitly supplied.
  final VcsTrust vcsTrust;

  /// The answerer channel of the runtime, or null when the context has none.
  final PromptChannel? prompts;

  /// The Kehai home, whose `auth.*` credential files the file tools refuse
  /// even when the permission gate let the call through; null when the
  /// context has none.
  final Directory? kehaiHome;

  /// The mutation capability for this call, or null without a session runtime.
  final FileMutation? mutation;
}

/// The runtime-owned capability for mutations in this call's session only.
abstract interface class ScratchMutator {
  /// Sets [key] to [value] after a live queue-head ownership/capacity check.
  Future<ScratchMutation> set(String key, String value);

  /// Deletes [key], or reports an explicit no-op when it is already absent.
  Future<ScratchMutation> delete(String key);
}

/// The result of a guarded scratch decision, not a call lifecycle decision.
final class ScratchMutation {
  /// Creates an accepted decision, including an absent-delete no-op.
  const ScratchMutation.accepted(this.message) : accepted = true;

  /// Creates a refusal that left scratch unchanged.
  const ScratchMutation.refused(this.message) : accepted = false;

  /// Whether the mutation was admitted or was an explicit successful no-op.
  final bool accepted;

  /// The safe result text, including current/proposed sizes on limit refusal.
  final String message;
}

/// One tool implementation.
abstract interface class Tool {
  /// Runs the call with the validated [input].
  ///
  /// It streams the whole output to `context.output` and returns how the call
  /// ended. Throwing settles the call `error` with the exception text.
  Future<ToolOutcome> run(ToolContext context, Map<String, Object?> input);
}

/// The call a [CallStage] looks at.
final class StageCall {
  /// Creates the description of a validated call.
  const StageCall({
    required this.tool,
    required this.callKey,
    required this.callId,
    required this.input,
  });

  /// The tool name.
  final String tool;

  /// The node key of the call.
  final String callKey;

  /// The provider's call id.
  final String callId;

  /// The validated arguments.
  final Map<String, Object?> input;
}

/// What a [CallStage] decided.
final class StageOutcome {
  /// The stage lets the call proceed.
  ///
  /// [record] is merged into the call node as `hooks` or `permission` before
  /// the call runs, and each of [diag] becomes a `[diag <source>] <text>` line.
  ///
  /// [grant] carries a session-grant decision: the reservation the runtime
  /// now owns, or the generation a covered call was matched in.
  const StageOutcome.proceed({this.record, this.diag = const [], this.grant})
    : denyReason = null;

  /// The stage refuses the call with [reason]; nothing runs and the call
  /// settles with envelope status `denied`.
  const StageOutcome.deny(
    String this.denyReason, {
    this.record,
    this.diag = const [],
  }) : grant = null;

  /// The session-grant decision the call proceeds under, or null.
  final GrantTicket? grant;

  /// The reason the call was refused, or `null` when it proceeds.
  final String? denyReason;

  /// What to record on the call node, or `null` for nothing.
  final Object? record;

  /// Diagnostic lines as `(source, text)`.
  final List<(String, String)> diag;
}

/// One step before a tool runs: the hook runner or the permission gate.
abstract interface class CallStage {
  /// Decides whether [call] proceeds. [cancel] fires when the turn is
  /// cancelled while the stage waits.
  Future<StageOutcome> check(StageCall call, CancelToken cancel);
}

/// A stage that lets every call proceed, for runtimes that need no gate.
final class AllowAllStage implements CallStage {
  /// Creates the stage.
  const AllowAllStage();

  @override
  Future<StageOutcome> check(StageCall call, CancelToken cancel) async =>
      const StageOutcome.proceed();
}

/// The runtime's end of a [ToolOutput]: a one-chunk-at-a-time rendezvous
/// with the result store.
final class OutputPipe implements ToolOutput {
  final Queue<_Chunk> _queue = Queue();
  _Chunk? _inFlight;
  Completer<void>? _wake;
  bool _closed = false;

  @override
  bool get isClosed => _closed;

  @override
  Future<void> write(List<int> bytes) {
    if (_closed || bytes.isEmpty) return Future.value();
    final chunk = _Chunk(bytes);
    _queue.add(chunk);
    _signal();
    return chunk.taken.future;
  }

  @override
  Future<void> writeText(String text) => write(utf8.encode(text));

  /// Stops accepting bytes. Chunks already accepted are still delivered to
  /// [chunks], which then ends.
  void close() {
    _closed = true;
    _signal();
  }

  /// The accepted chunks, in order, for the result store to consume.
  ///
  /// Each chunk's [write] completes when the store asks for the next one. If
  /// the store stops listening, the pipe closes and no write stays pending.
  Stream<List<int>> chunks() async* {
    try {
      while (true) {
        if (_queue.isEmpty) {
          if (_closed) return;
          final wake = _wake = Completer<void>();
          await wake.future;
          continue;
        }
        final chunk = _inFlight = _queue.removeFirst();
        yield chunk.bytes;
        _inFlight = null;
        chunk.taken.complete();
      }
    } finally {
      _closed = true;
      final inFlight = _inFlight;
      if (inFlight != null && !inFlight.taken.isCompleted) {
        inFlight.taken.complete();
      }
      for (final chunk in _queue) {
        chunk.taken.complete();
      }
      _queue.clear();
    }
  }

  void _signal() {
    final wake = _wake;
    _wake = null;
    if (wake != null && !wake.isCompleted) wake.complete();
  }
}

final class _Chunk {
  _Chunk(this.bytes);

  final List<int> bytes;
  final Completer<void> taken = Completer<void>();
}
