/// The tool-call runtime: one lifecycle for every model tool call.
///
/// A call is validated, recorded as the tree node `body/calls/<key>`, passed
/// through the hook and permission stages, run by its [Tool], and settled. Its
/// whole output goes to the result store; the model sees only the envelope
/// the central composer renders from the stored result. Every node update is
/// one guarded append (`SessionWriter.applyGuarded`) that checks ownership
/// (the node exists, carries this call's `attempt` and is not terminal), and
/// the terminal update, which references the stored result, additionally
/// needs the result's descriptor in the tree (design D3 and D9, ADR 0010).
library;

import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import '../config/user_config.dart';
import '../jobs/recovery.dart';
import '../jobs/supervisor.dart';
import '../permissions/gate.dart';
import '../permissions/grants.dart';
import '../provider/provider.dart';
import '../results/composer.dart';
import '../results/descriptor.dart';
import '../results/result_store.dart';
import '../results/search.dart';
import '../session/errors.dart';
import '../session/mutations.dart';
import '../session/path.dart';
import '../session/record.dart';
import '../session/write_gate.dart';
import '../session/writer.dart';
import '../session/scratch.dart';
import '../shell/detect.dart';
import '../hooks/hook_stage.dart';
import '../permissions/workspace_paths.dart';
import '../workspace/project_root.dart';
import '../workspace/vcs_collector.dart' show VcsTrust;

import 'agent.dart';
import 'ask.dart';
import 'child_env.dart';
import 'bash.dart';
import 'edit.dart';
import 'job_tool.dart';
import 'result_tools.dart';
import 'read.dart';
import 'roster.dart';
import 'schema.dart';
import 'search.dart';
import 'scratch.dart';
import 'skill.dart';
import '../loop/selection.dart';
import 'mutation_runs.dart';
import 'tool.dart';
import 'write.dart';

/// The most calls that run at once.
const int maxRunningCalls = 8;

/// The most calls that wait, in arrival order, for a running slot.
const int maxQueuedCalls = 32;

/// How many times a terminal record is retried after its descriptor vanished.
const int _maxSettleRetries = 16;

const Set<String> _terminalStatuses = {'settled', 'failed', 'cancelled'};

int _mutationSequenceHigh(Object? vcs) {
  if (vcs == null) return 0;
  if (vcs is! Map<String, Object?>) {
    throw StateError('Invalid mutation sequence metadata.');
  }
  if (!vcs.containsKey('seqHigh')) return 0;
  final high = vcs['seqHigh'];
  if (high is! int || high < 0) {
    throw StateError('Invalid mutation sequence metadata.');
  }
  return high;
}

/// The tools every runtime has unless [ToolRuntime.attach] is given its own.
///
/// [rg] is the one resolution of `rg` made at attach.
Map<String, Tool> _builtinTools(LazyRg rg) => {
  'read': const ReadTool(),
  'edit': const EditTool(),
  'write': const WriteTool(),
  'grep': GrepTool.lazy(rg.call),
  'find': FindTool.lazy(rg.call),
  'ls': const LsTool(),
  'ask': const AskTool(),
  'read_more': const ReadMoreTool(),
  'search_result': SearchResultTool(ResultSearcher()),
  'bash': const BashTool(),
  'job': const JobTool(),
  'skill': const SkillTool(),
  'agent': AgentTool(),
  'scratch_set': const ScratchSetTool(),
  'scratch_del': const ScratchDelTool(),
};

/// The node key `c-<12 hex>` of the provider call id [callId].
///
/// It is the first 12 hex digits of the SHA-256 of the UTF-8 call id, so any
/// provider id becomes a valid path segment.
String callKey(String callId) =>
    'c-${sha256.convert(utf8.encode(callId)).toString().substring(0, 12)}';

/// A call node was removed, replaced or finalized by someone else, so the
/// runtime's update was refused and nothing was appended.
///
/// This happens when a rewind removed the node while its call was running.
final class StaleCallError implements Exception {
  /// Creates the error for the node [key].
  const StaleCallError(this.key);

  /// The node key.
  final String key;

  @override
  String toString() => 'StaleCallError: call $key no longer owns its node';
}

/// Test seams of the runtime.
final class ToolRuntimeSeams {
  /// Creates seams; every callback is optional.
  const ToolRuntimeSeams({
    this.beforeSettle,
    this.onStale,
    this.beforeMutationEffect,
    this.beforeRunning,
    this.rgProbeTimeout = defaultRgProbeTimeout,
  });

  /// Runs after a call's stages passed and before its `running` record is
  /// submitted to the writer.
  final Future<void> Function(String key)? beforeRunning;

  /// How long the `rg --version` probe may take.
  final Duration rgProbeTimeout;

  /// Runs after a call's result descriptor is registered and before the
  /// record that references it is appended; a rewind may land here.
  final Future<void> Function(String key)? beforeSettle;

  /// Runs when a guarded update to the call node [key] came back `stale`.
  final void Function(String key)? onStale;

  /// Runs after a file mutation is visible and before its effect is queued.
  final Future<void> Function(String key)? beforeMutationEffect;
}

/// Runs tool calls against one session.
///
/// Created by [attach]. Calls are submitted with [run]; up to
/// [maxRunningCalls] run at once and up to [maxQueuedCalls] wait. A tool
/// failure never throws from [run]: the model always gets an envelope. The
/// only exceptions are the writer's `StorageError`, after which the runtime
/// admits nothing more (the session must be reopened), and a [StaleCallError].
final class ToolRuntime {
  ToolRuntime._(
    this.writer,
    this.store,
    this.workspace,
    this.config,
    this.yolo,
    this._tools,
    this._hooks,
    this._gate,
    this.prompts,
    this._seams,
    this.kehaiHome,
    this.shell,
    this.jobs,
    this.mutations,
    this._repositoryRoot,
    this.writeGate,
    this.roster,
    this.model,
    this.effort,
    this.vcsTrust,
  );

  /// Attaches a runtime to [writer] and [store].
  ///
  /// [tools] are the available implementations by tool name; a roster tool
  /// without one fails its calls as unavailable. [hooks] and [gate] are the
  /// stages every call passes before it runs, in that order, after its
  /// arguments were validated. [hooks] defaults to the [HookStage] built from
  /// the hooks of [config], or to [AllowAllStage] when it has none. [gate]
  /// defaults to the [PermissionGate] built
  /// from [workspace], [config], [yolo], [answerer] and [kehaiHome], which
  /// then must be given.
  ///
  /// The shell is detected here, once, unless [shell] gives the detection to
  /// use. [posixShell] says whether `bash` runs under a POSIX shell, because a
  /// command is proven read-only only under one; it defaults to what the
  /// detected shell is (PowerShell is never proven, a missing shell neither).
  ///
  /// [config] defaults to `config.json` in [kehaiHome] (the defaults when the
  /// file is missing, or when there is no home); an invalid file throws a
  /// `ConfigError` before anything starts.
  ///
  /// [roster] narrows the offered tools to those names (a child engine's
  /// role); null offers the whole roster.
  ///
  /// [answerer] receives questions and permission prompts; without one the
  /// session is headless.
  ///
  /// [grants] is the engine run's session-grant table, shared with the gate;
  /// [environment] is the one whose `PATH` the gate it builds resolves
  /// programs with, the process environment when null.
  ///
  /// Resume finalization (design D12) runs here before any call is admitted.
  static Future<ToolRuntime> attach(
    SessionWriter writer,
    ResultStore store, {
    required Directory workspace,
    UserConfig? config,
    VcsTrust? vcsTrust,
    bool yolo = false,
    Answerer? answerer,
    Directory? kehaiHome,
    bool? posixShell,
    ShellDetection? shell,
    Map<String, Tool> tools = const {},
    CallStage? hooks,
    CallStage? gate,
    ToolRuntimeSeams seams = const ToolRuntimeSeams(),
    JobHooks jobHooks = const JobHooks(),
    WriteGate? writeGate,
    Set<String>? roster,
    String? model,
    String? effort,
    SessionGrants? grants,
    Map<String, String>? environment,
  }) async {
    grants ??= SessionGrants();
    if (gate == null && kehaiHome == null) {
      throw ArgumentError.value(
        kehaiHome,
        'kehaiHome',
        'required when no gate is given',
      );
    }
    // Read before anything starts: an invalid file stops attach with a
    // ConfigError and nothing is left running.
    config ??= kehaiHome == null
        ? const UserConfig()
        : UserConfig.load(kehaiHome.path);
    // Detected once, now. A missing shell never fails attach: it fails the
    // `bash` calls, and the other tools work.
    final detection =
        shell ??
        detectShell(workspaceRoot: realPath(workspace.path) ?? workspace.path);
    final prompts = PromptChannel(answerer);
    final mutationMeta = writer.tree.get(SessionPath.parse('meta'));
    if (mutationMeta is! Map<String, Object?> ||
        mutationMeta['session'] is! String) {
      throw StateError('The session has no mutation ownership metadata.');
    }
    final mutations = MutationRuns(
      sequence: MutationSequence(_mutationSequenceHigh(mutationMeta['vcs'])),
      session: mutationMeta['session']! as String,
    );
    final repositoryRoot = projectRoot(workspace.path);
    writeGate ??= WriteGate();
    final jobs = JobSupervisor(
      writer,
      store,
      hooks: jobHooks,
      writeGate: writeGate,
    );
    // Resolved once, when the first grep or find needs it, as a job of the
    // supervisor; a missing `rg` never fails attach, it fails those calls.
    final rgPath = config.rgPath;
    final rg = LazyRg(
      () => resolveRg(
        rgPath: rgPath,
        workspaceRoot: realPath(workspace.path) ?? workspace.path,
        configPath: kehaiHome == null
            ? configFileName
            : p.join(kehaiHome.path, configFileName),
        jobs: jobs,
        setsid: detection.shell?.setsid,
        probeTimeout: seams.rgProbeTimeout,
      ),
    );
    // Hooks come from the user's configuration only (design D14).
    final hookStage =
        hooks ??
        (config.hooks.isEmpty
            ? const AllowAllStage()
            : HookStage(
                hooks: config.hooks,
                jobs: jobs,
                store: store,
                workspace: realPath(workspace.path) ?? workspace.path,
                environment: shellEnvironment(
                  Platform.environment,
                  passthrough: config.envPassthrough,
                ),
                session: () =>
                    writer.tree.get(SessionPath.parse('meta/session')),
                setsid: detection.shell?.setsid,
              ));
    final runtime = ToolRuntime._(
      writer,
      store,
      workspace,
      config,
      yolo,
      Map.unmodifiable({..._builtinTools(rg), ...tools}),
      hookStage,
      gate ??
          PermissionGate(
            workspace: workspace,
            kehaiHome: kehaiHome!,
            prompts: prompts,
            config: config,
            yolo: yolo,
            posixShell: posixShell ?? detection.shell?.isPosix ?? false,
            grants: grants,
            environment: environment,
          ),
      prompts,
      seams,
      kehaiHome,
      detection,
      jobs,
      mutations,
      repositoryRoot,
      writeGate,
      roster,
      model,
      effort,
      vcsTrust ?? VcsTrust.untrusted,
    );
    runtime
      ..grants = grants
      .._watchRewinds();
    // A held grant reservation refuses a rewind (design D12).
    final table = grants;
    writer.rewindGuards.add(() => table.reserved > 0);
    runtime.jobs
      ..liveCallKeys = (() => {
        ...runtime._live.keys,
        ...runtime.mutations.activeCallKeys,
      })
      ..afterReconcile = runtime._cancelRewoundCalls;
    runtime.jobs.recovery.mutationSequence = runtime.mutations.sequence;
    writer.liveMutationTargets = () => runtime.mutations.liveTargets;
    try {
      runtime.resumed = await runtime.jobs.recovery.resume();
      runtime.mutations.rebuildOpenCallKeys(runtime.writer.tree.toJson());
    } on Object {
      await runtime.jobs.close();
      rethrow;
    }
    return runtime;
  }

  /// The session writer.
  final SessionWriter writer;

  /// The result store of the same session.
  final ResultStore store;

  /// The workspace root.
  final Directory workspace;

  /// The user configuration.
  final UserConfig config;

  /// Invocation-bound authority for automatic VCS observation.
  final VcsTrust vcsTrust;

  /// Whether the user asked to skip permission prompts.
  final bool yolo;

  /// The channel the answerer replies through, by call key.
  final PromptChannel prompts;

  /// The Kehai home, or null when the runtime was given a gate instead.
  final Directory? kehaiHome;

  /// The shell detected at attach, or what was tried when none was found.
  final ShellDetection shell;

  /// The supervisor of every process the tools start (design D8).
  final JobSupervisor jobs;

  /// The engine-wide registry for live filesystem mutation attempts.
  final MutationRuns mutations;

  final String _repositoryRoot;

  /// The gate every writer operation of the runtime passes (design D17); the
  /// supervisor shares it.
  final WriteGate writeGate;

  /// The names of the roster tools this runtime offers, or null for all of
  /// them. A child engine narrows it to its role's tools (design D9); a call
  /// naming any other tool fails as an unknown tool.
  final Set<String>? roster;

  /// The model slug the engine runs, which an `agent` call without a model of
  /// its own gives its child; null when the runtime has none.
  final String? model;

  /// The immutable resolved effort, or null for provider default.
  final String? effort;

  /// What attach finalized before it admitted any call (design D12).
  ResumeReport resumed = ResumeReport.none;

  final Map<String, Tool> _tools;
  final CallStage _hooks;
  final CallStage _gate;
  final ToolRuntimeSeams _seams;

  late final Map<String, ToolDefinition> _definitions = {
    for (final d in toolDefinitions)
      if (roster?.contains(d.name) ?? true) d.name: d,
  };
  final Map<String, _Live> _live = {};
  final Queue<_Live> _waiting = Queue();
  int _running = 0;
  StorageError? _fatal;
  bool _closed = false;

  /// The tools the model may call, with their argument schemas.
  late final List<ToolSpec> specs = List.unmodifiable([
    for (final d in _definitions.values)
      if (d.name == 'bash')
        ToolSpec(
          name: d.name,
          description:
              '${d.description} ${shell.shell == null ? 'No shell was found '
                        '(${shell.failure}); calls fail.' : 'The shell is '
                        '${shell.shell!.name}.'}',
          parametersJsonSchema: d.schema,
        )
      else
        d.spec,
  ]);

  /// Runs [call] and returns the output that answers it.
  ///
  /// With [cancel], the call ends `cancelled` with reason `user` when that
  /// exchange token is cancelled, also when it was cancelled before the call
  /// was admitted (design D5); such a call is still recorded, without hooks,
  /// prompt or effect.
  ///
  /// [stepTurn] is accepted as the call's origin only when that step contains
  /// the exact provider call-output link.
  ///
  /// The output is the composed envelope for the call's stored result. Throws
  /// the writer's `StorageError` when the journal is unusable, and from then
  /// on for every later call.
  Future<ToolOutputItem> run(
    ToolCall call, {
    CancelToken? cancel,
    int? stepTurn,
    ExchangeSelection? selection,
  }) async {
    _ensureUsable();
    final live = _Live(
      call,
      callKey(call.callId),
      stepTurn: _linkedStepTurn(call, stepTurn),
      selection: selection,
    );
    if (_live.containsKey(live.key)) {
      throw StateError('call id ${call.callId} is already running');
    }
    _live[live.key] = live;
    void Function()? detach;
    if (cancel != null) {
      void fromExchange() {
        live.cancelReason ??= 'user';
        live.token.cancel();
      }

      if (cancel.isCancelled) {
        fromExchange();
        live.preCancelled = true;
      } else {
        detach = cancel.listen(fromExchange);
      }
    }
    try {
      final text = await _drive(live);
      return ToolOutputItem(callId: call.callId, output: text);
    } on StaleCallError {
      live.token.cancel();
      rethrow;
    } finally {
      detach?.call();
      if (!live.terminal.isCompleted) live.terminal.complete('lost');
      _leave(live);
      _live.remove(live.key);
    }
  }

  int? _linkedStepTurn(ToolCall call, int? candidate) {
    if (candidate == null || candidate < 0) return null;
    final step = writer.tree.get(
      SessionPath.parse('body/steps/s-${candidate.toString().padLeft(8, '0')}'),
    );
    return mutationOutputLinkMatches(
          step,
          callKey: callKey(call.callId),
          callId: call.callId,
          tool: call.name,
          argumentsHash: mutationArgumentsDigest(call.argumentsJson),
        )
        ? candidate
        : null;
  }

  /// Cancels every pending and running call with reason `user`.
  ///
  /// Pending calls are cancelled first, then running ones. Each is recorded
  /// `cancelled` before this returns. Jobs already moved to the background are
  /// not touched. Returns how many calls ended `cancelled`; a call that
  /// settled first is not counted.
  Future<int> cancelTurn() => _cancelAll('user');

  /// Cancels job [id] (design D10) and returns how it ended; see
  /// [JobSupervisor.cancelJob].
  Future<CancelOutcome> cancelJob(String id) => jobs.cancelJob(id);

  /// Cancels the calls live now with reason `shutdown`, like [cancelTurn],
  /// without closing the runtime; the server calls it when its input ends.
  ///
  /// The reasons are set before this returns its future, so cancelling the
  /// exchange token right after cannot give those calls reason `user`.
  Future<int> cancelForShutdown() => _cancelAll('shutdown');

  /// Stops admitting calls and cancels the ones still live, jobs included.
  Future<void> close() async {
    _closed = true;
    await _rewinds?.cancel();
    _rewinds = null;
    await _cancelAll('shutdown');
    await jobs.close();
  }

  StreamSubscription<CommittedUpdate>? _rewinds;

  /// Clears the grants on every committed rewind (design D9); when the
  /// subscription falls behind, it clears them too, since a rewind may have
  /// been missed, and subscribes again.
  void _watchRewinds() {
    _rewinds = writer.subscribe().listen(
      (update) {
        if (update.record.op == Op.rewind) grants.revoke();
      },
      onError: (Object _) => grants.revoke(),
      onDone: () {
        _rewinds = null;
        if (!_closed && writer.state == WriterState.ready) _watchRewinds();
      },
    );
  }

  Future<int> _cancelAll(String reason) async {
    final calls = _live.values.toList();
    // Every call gets its reason now: a running call is cancelled only after
    // the pending ones ended, and a cancelled exchange token would otherwise
    // give it `user` first.
    for (final call in calls) {
      call.cancelReason ??= reason;
    }
    var cancelled = 0;
    for (final running in [false, true]) {
      final group = [
        for (final c in calls)
          if (c.running == running) c,
      ];
      for (final call in group) {
        call.cancelReason ??= reason;
        call.token.cancel();
      }
      final ended = await Future.wait(group.map((c) => c.terminal.future));
      cancelled += ended.where((status) => status == 'cancelled').length;
    }
    return cancelled;
  }

  /// The engine run's session grants (design D9), shared with the gate.
  late final SessionGrants grants;

  /// Cancels the live calls whose nodes a rewind removed or replaced (design
  /// D11). The call's update would be refused as stale anyway; this stops its
  /// tool early.
  Future<void> _cancelRewoundCalls() async {
    final targets = mutations.liveTargets.toList();
    if (targets.isNotEmpty) {
      await _write(
        () => writer.applyGuarded((read) {
          final lost = [
            for (final mutation in targets)
              if (read(mutation.callPath) case final Map<String, Object?> node
                  when node['attempt'] != mutation.runId ||
                      node['target'] != mutation.target ||
                      node['temporary'] != mutation.temporary)
                mutation,
          ];
          final meta = read('meta');
          if (meta is! Map<String, Object?>) {
            throw StateError('Session mutation metadata is missing.');
          }
          final fields = preserveMutationTargets(meta, lost);
          if (fields.isEmpty) {
            return const GuardedRefusal('already preserved');
          }
          return GuardedAppend(
            JournalRecord(
              turn: writer.currentTurn,
              path: 'meta',
              op: Op.merge,
              value: fields,
            ),
          );
        }),
      );
    }
    final tree = writer.tree;
    mutations.rebuildOpenCallKeys(tree.toJson());
    for (final live in _live.values) {
      if (!live.created || live.token.isCancelled) continue;
      final node = tree.get(SessionPath.parse(live.path));
      if (node is Map<String, Object?> && node['attempt'] == live.attempt) {
        continue;
      }
      live.cancelReason ??= 'rewound';
      live.token.cancel();
    }
  }

  void _ensureUsable() {
    if (_closed) throw StateError('the tool runtime is closed');
    final fatal = _fatal;
    if (fatal != null) throw fatal;
    if (writer.state != WriterState.ready) {
      throw _fatal = const StorageError(
        'the session writer is not usable; reopen the session',
      );
    }
  }

  Future<String> _drive(_Live live) async {
    final call = live.call;
    final definition = _definitions[call.name];
    final input = parseArguments(call.argumentsJson);
    live
      ..tool = call.name
      ..version = definition?.version ?? 0
      ..input = input ?? call.argumentsJson;

    // Validation fails a call before it takes a slot or has any effect.
    var failure = live.preCancelled
        ? null
        : _validationFailure(call.name, definition, input);
    var queued = false;
    if (failure == null && !live.preCancelled) {
      if (_running < maxRunningCalls) {
        _running++;
        live.holdsSlot = true;
      } else if (_waiting.length < maxQueuedCalls) {
        _waiting.add(live);
        queued = true;
      } else {
        failure = (
          'tool busy',
          'tool busy: $maxRunningCalls calls running and $maxQueuedCalls '
              'waiting',
        );
      }
    }

    if (!await _create(live)) {
      throw StateError('call id ${call.callId} was already used');
    }
    if (live.preCancelled) return _cancelledBeforeRun(live);
    if (failure != null) {
      final (summary, body) = failure;
      return _finishText(
        live,
        'failed',
        ResultStatus.error,
        summary,
        body,
        reason: summary,
      );
    }
    if (queued) {
      await Future.any([live.granted.future, live.token.whenCancelled]);
      if (!live.granted.isCompleted) {
        _waiting.remove(live);
        return _cancelledBeforeRun(live);
      }
    }
    return _execute(live, input!);
  }

  (String, String)? _validationFailure(
    String name,
    ToolDefinition? definition,
    Map<String, Object?>? input,
  ) {
    if (definition == null) return ('unknown tool', 'unknown tool $name');
    if (input == null) return ('invalid arguments', notAnObjectMessage);
    final violations = validateArguments(definition.schema, input);
    if (violations.isNotEmpty) {
      return (
        'invalid arguments',
        'invalid arguments for $name:\n${violations.join('\n')}',
      );
    }
    final broken = definition.check?.call(input) ?? const [];
    if (broken.isNotEmpty) {
      return (
        'invalid arguments',
        'invalid arguments for $name:\n${broken.join('\n')}',
      );
    }
    if (!_tools.containsKey(name)) {
      return ('tool unavailable', '$name is not available in this build');
    }
    return null;
  }

  Future<String> _execute(_Live live, Map<String, Object?> input) async {
    if (live.token.isCancelled) return _cancelledBeforeRun(live);
    final mutationTool = live.tool == 'edit' || live.tool == 'write';
    final mutationRun = mutationTool
        ? mutations.reserve(
            callKey: live.key,
            attempt: live.attempt,
            callPath: live.path,
            callId: live.call.callId,
            tool: live.call.name,
            argumentsJson: live.call.argumentsJson,
            stepTurn: live.stepTurn,
          )
        : null;
    if (mutationTool && mutationRun == null) {
      final reason =
          '$maxUnfinishedMutationRuns unfinished runs (limit '
          '$maxUnfinishedMutationRuns)';
      return _finishText(
        live,
        'failed',
        ResultStatus.error,
        reason,
        '${live.tool} refused: $reason',
        reason: reason,
      );
    }
    try {
      return await _executeReserved(live, input, mutationRun);
    } finally {
      // Once invocation begins, _trackMutationRun releases the slot only
      // after the actual tool future settles.
      if (mutationRun != null &&
          !live.running &&
          mutations.targetOf(mutationRun) == null) {
        mutations.releaseUntargeted(mutationRun);
      }
    }
  }

  Future<String> _executeReserved(
    _Live live,
    Map<String, Object?> input,
    MutationRun? mutationRun,
  ) async {
    if (live.token.isCancelled) return _cancelledBeforeRun(live);
    final stageCall = StageCall(
      tool: live.tool,
      callKey: live.key,
      callId: live.call.callId,
      input: input,
    );
    Map<String, Object?>? permission;
    GrantTicket? ticket;
    // Hooks (group 11) run first, then the permission gate.
    for (final (stage, field) in [(_hooks, 'hooks'), (_gate, 'permission')]) {
      final outcome = await _runStage(stage, stageCall, live);
      if (outcome == null) return _cancelledBeforeRun(live);
      if (outcome.record != null) live.extra[field] = outcome.record;
      if (field == 'permission' && outcome.record is Map<String, Object?>) {
        permission = outcome.record! as Map<String, Object?>;
      }
      if (field == 'permission') ticket = outcome.grant;
      live.diag.addAll(outcome.diag);
      final denied = outcome.denyReason;
      if (denied != null) {
        return _finishText(
          live,
          'settled',
          ResultStatus.denied,
          'denied',
          denied,
        );
      }
      if (live.token.isCancelled) {
        _dropGrant(live, ticket);
        return _cancelledBeforeRun(live);
      }
    }

    if (ticket == null) {
      await _update(live, {'status': 'running', ...live.takeExtra()});
    } else {
      final refused = await _runningUnderGrant(live, ticket);
      if (refused != null) return refused;
    }
    live.running = true;

    final pipe = OutputPipe();
    final stored = store.storeResult(pipe.chunks());
    final context = ToolContext(
      callKey: live.key,
      callId: live.call.callId,
      output: pipe,
      cancel: live.token,
      workspace: workspace,
      config: config,
      vcsTrust: vcsTrust,
      prompts: prompts,
      kehaiHome: kehaiHome,
      shell: shell,
      jobs: jobs,
      permission: permission,
      grantStart: ticket?.start,
      capacity: () => _capacityOf(live),
      model: live.selection?.model ?? model,
      effort: live.selection == null ? effort : live.selection!.effort,
      yolo: yolo,
      mutation: mutationRun == null
          ? null
          : _mutationCapability(live, mutationRun),
      scratch: live.tool == 'scratch_set' || live.tool == 'scratch_del'
          ? _CallScratch(this, live)
          : null,
    );
    final actualTool = _invoke(_tools[live.tool]!, context, input);
    final tool = mutationRun == null
        ? actualTool
        : _trackMutationRun(live, mutationRun, actualTool);
    late _Step first;
    try {
      first = await Future.any<_Step>([
        tool.then(_ToolDone.new),
        live.token.whenCancelled.then((_) => const _Cancelled()),
        stored.then(_StoreEnded.new),
      ]);
    } on Object {
      pipe.close();
      await stored;
      rethrow;
    }
    // A tool that returned because its call was cancelled can win the race
    // against the token; the call still ends cancelled.
    if (first is _ToolDone && live.token.isCancelled) {
      first = const _Cancelled();
    }
    switch (first) {
      case _ToolDone(:final outcome):
        pipe.close();
        final written = await stored;
        // A tool that answers with a result the job supervisor stored has
        // nothing of its own to store.
        final answer = outcome.result;
        final lost = outcome.storage;
        return _terminate(
          live,
          lifecycle: outcome.failed ? 'failed' : 'settled',
          envelope: outcome.status,
          summary: outcome.summary,
          write: lost != null
              ? ResultStorageFailed(lost.bytesAccepted, '', lost.error)
              : answer != null && written is! ResultStorageFailed
              ? ResultComplete(answer)
              : written,
          complete: outcome.complete,
          composed: outcome.composed && answer == null,
          reason: outcome.failed ? outcome.reason ?? outcome.summary : null,
          policy: outcome.policy,
          notrunc: outcome.notrunc,
          capacityTokens: outcome.capacityTokens,
        );
      case _Cancelled():
        pipe.close();
        final written = await stored;
        unawaited(_late(live, tool));
        // A call whose output lives in its job answers with what the job
        // printed; the job is terminated through the supervisor first.
        final partial = await jobs.cancelCallJob(
          live.key,
          reason: live.cancelReason ?? 'user',
        );
        return _terminate(
          live,
          lifecycle: 'cancelled',
          envelope: ResultStatus.error,
          summary: 'cancelled: ${live.cancelReason}',
          write: partial != null && written is! ResultStorageFailed
              ? ResultComplete(partial)
              : written,
          complete: false,
          reason: live.cancelReason,
        );
      case _StoreEnded(:final write):
        // The store stopped listening, so the producer must stop too.
        live.token.cancel();
        pipe.close();
        unawaited(_late(live, tool));
        return _terminate(
          live,
          lifecycle: 'failed',
          envelope: ResultStatus.error,
          summary: 'storage failure',
          write: write,
          complete: false,
        );
    }
  }

  FileMutation _mutationCapability(_Live live, MutationRun run) => FileMutation(
    target: (absolute, temporary) =>
        _recordMutationTarget(live, run, absolute, temporary),
    effect: (hash) => _recordMutationEffect(live, run, hash),
  );

  Future<bool> _recordMutationTarget(
    _Live live,
    MutationRun run,
    String absolute,
    String absoluteTemporary,
  ) async {
    final target = _repoRelativeMutationTarget(absolute);
    final temporary = _repoRelativeMutationTarget(absoluteTemporary);
    if (target == null || temporary == null) return false;
    final outcome = await _write(
      () => writer.applyGuarded((read) {
        final node = read(live.path);
        if (!identical(_live[live.key], live) ||
            !mutations.isActive(run) ||
            live.token.isCancelled ||
            node is! Map<String, Object?> ||
            node['attempt'] != run.attempt ||
            _terminalStatuses.contains(node['status']) ||
            (node['target'] != null && node['target'] != target) ||
            (node['temporary'] != null && node['temporary'] != temporary)) {
          return const GuardedRefusal('stale');
        }
        final boundary = node['target'] == null
            ? _mutationSequenceHigh(read('meta/vcs'))
            : null;
        if (!mutations.publish(run, target, temporary)) {
          return const GuardedRefusal('stale');
        }
        return GuardedAppend(
          JournalRecord(
            turn: writer.currentTurn,
            path: live.path,
            op: Op.merge,
            value: {
              'target': target,
              'temporary': temporary,
              'targetAfterSeq': ?boundary,
            },
          ),
        );
      }),
    );
    return outcome is Applied;
  }

  String? _repoRelativeMutationTarget(String absolute) {
    final canonical = realPath(absolute);
    if (canonical == null) return null;
    final relative = p.relative(canonical, from: _repositoryRoot);
    return p.posix.joinAll(p.split(relative));
  }

  Future<void> _recordMutationEffect(
    _Live live,
    MutationRun run,
    String hash,
  ) async {
    await _seams.beforeMutationEffect?.call(live.key);
    final mutation = mutations.targetOf(run);
    if (mutation == null) return;
    await _write(
      () => writer.recordMutationEffect(
        mutation,
        hash,
        sequence: mutations.sequence,
        owns: (read) {
          final node = read(live.path);
          return identical(_live[live.key], live) &&
              mutations.isActive(run) &&
              !live.token.isCancelled &&
              node is Map<String, Object?> &&
              node['attempt'] == run.attempt &&
              node['target'] == mutation.target &&
              node['temporary'] == mutation.temporary &&
              !_terminalStatuses.contains(node['status']);
        },
      ),
    );
  }

  Future<ToolOutcome> _trackMutationRun(
    _Live live,
    MutationRun run,
    Future<ToolOutcome> tool,
  ) async {
    try {
      return await tool;
    } finally {
      final mutation = mutations.targetOf(run);
      if (mutation == null) {
        mutations.releaseUntargeted(run);
      } else {
        await _write(
          () => writer.finishMutation(
            mutation,
            sequence: mutations.sequence,
            retire: (read) {
              final node = read(mutation.callPath);
              final open =
                  node is Map<String, Object?> &&
                  (node['tool'] == 'edit' || node['tool'] == 'write') &&
                  node['target'] is String &&
                  node['quiesced'] != true;
              final finishedCall = mutations.finishedCall(
                run,
                callNode: node,
                stepNode: run.stepTurn == null
                    ? null
                    : read(
                        'body/steps/s-'
                        '${run.stepTurn!.toString().padLeft(8, '0')}',
                      ),
              );
              mutations.retire(
                run,
                currentCallOpen: open,
                finishedCall: finishedCall,
              );
            },
          ),
        );
      }
    }
  }

  /// Runs a stage, or returns `null` when the turn is cancelled first.
  Future<StageOutcome?> _runStage(
    CallStage stage,
    StageCall call,
    _Live live,
  ) async {
    Future<StageOutcome> check() async {
      try {
        return await stage.check(call, live.token);
      } on Object catch (e) {
        return StageOutcome.deny('stage failed: $e');
      }
    }

    final checked = check();
    final outcome = await Future.any<StageOutcome?>([
      checked,
      live.token.whenCancelled.then((_) => null),
    ]);
    // Cancellation won the race: a late outcome's reservation is released,
    // since no record of it will be written.
    if (outcome == null) {
      unawaited(checked.then((late) => late.grant?.reservation?.release()));
    }
    return outcome;
  }

  /// Releases the reservation of a call that ends before its `running`
  /// record was taken, and rewrites a granting record so that none says
  /// `scope: session` (design D9).
  void _dropGrant(_Live live, GrantTicket? ticket) {
    final reservation = ticket?.reservation;
    if (reservation == null) return;
    reservation.release();
    live.extra['permission'] = const {
      'decision': 'allow',
      'by': 'answer',
      'scope': 'none',
      'reason': grantCancelledReason,
    };
  }

  /// Writes the `running` record of a call allowed under a session grant
  /// or by an `allow-session` answer, deciding at the writer's queue head
  /// (design D9): a call cancelled by then is dropped, one whose decision is
  /// older than a committed rewind is refused, and otherwise the record is
  /// appended and, once it commits, the reservation becomes a grant.
  ///
  /// Returns the call's output when it ended here, or null to run it.
  Future<String?> _runningUnderGrant(_Live live, GrantTicket ticket) async {
    await _seams.beforeRunning?.call(live.key);
    if (live.token.isCancelled) {
      _dropGrant(live, ticket);
      return _cancelledBeforeRun(live);
    }
    final fields = {'status': 'running', ...live.takeExtra()};
    var stop = '';
    final GuardedOutcome outcome;
    try {
      outcome = await _write(
        () => writer.applyGuarded((read) {
          final node = read(live.path);
          if (node is! Map<String, Object?> ||
              node['attempt'] != live.attempt ||
              _terminalStatuses.contains(node['status'])) {
            return const GuardedRefusal('stale');
          }
          if (live.token.isCancelled) {
            stop = 'cancelled';
            return const GuardedRefusal('cancelled');
          }
          if (ticket.revoked) {
            stop = 'revoked';
            return const GuardedRefusal('revoked');
          }
          return GuardedAppend(
            JournalRecord(
              turn: writer.currentTurn,
              path: live.path,
              op: Op.merge,
              value: fields,
            ),
          );
        }),
      );
    } on Object {
      ticket.reservation?.release();
      rethrow;
    }
    if (outcome is Applied) {
      ticket.reservation?.install();
      if (live.token.isCancelled) return _cancelledBeforeRun(live);
      return null;
    }
    // Nothing was appended: the pending fields go back for the terminal
    // record.
    live.extra.addAll(fields..remove('status'));
    switch (stop) {
      case 'cancelled':
        _dropGrant(live, ticket);
        return _cancelledBeforeRun(live);
      case 'revoked':
        ticket.reservation?.release();
        live.extra['permission'] = const {
          'decision': 'deny',
          'by': 'session',
          'reason': grantRevokedReason,
        };
        return _finishText(
          live,
          'settled',
          ResultStatus.denied,
          'denied',
          grantRevokedReason,
        );
      default:
        ticket.reservation?.release();
        _seams.onStale?.call(live.key);
        throw StaleCallError(live.key);
    }
  }

  Future<ToolOutcome> _invoke(
    Tool tool,
    ToolContext context,
    Map<String, Object?> input,
  ) async {
    try {
      return await tool.run(context, input);
    } on StorageError {
      rethrow;
    } on Object catch (e) {
      return ToolOutcome(
        status: ResultStatus.error,
        summary: 'tool error: $e',
        complete: false,
      );
    }
  }

  /// A completion that arrives after the call was already finalized. The
  /// ownership guard refuses it; nothing is appended.
  Future<void> _late(_Live live, Future<ToolOutcome> tool) async {
    try {
      // Only after the call's own terminal record: a completion that merely
      // arrives first must not win against the finalization in progress.
      await live.terminal.future;
      final outcome = await tool;
      final result = await _guarded(live, {
        'status': 'settled',
        'envelope': outcome.status.name,
        'summary': outcome.summary,
      });
      if (result is Refused) _seams.onStale?.call(live.key);
    } on StorageError catch (error) {
      _fatal ??= error;
    } on Object {
      // The call is final; a late completion must never surface.
    }
  }

  Future<String> _cancelledBeforeRun(_Live live) => _finishText(
    live,
    'cancelled',
    ResultStatus.error,
    'cancelled: ${live.cancelReason}',
    '',
    reason: live.cancelReason,
  );

  /// Stores [body] as the call's result and records the terminal state.
  Future<String> _finishText(
    _Live live,
    String lifecycle,
    ResultStatus envelope,
    String summary,
    String body, {
    String? reason,
  }) async {
    final write = await store.storeResult(
      body.isEmpty
          ? const Stream<List<int>>.empty()
          : Stream.value(utf8.encode(body)),
    );
    return _terminate(
      live,
      lifecycle: lifecycle,
      envelope: envelope,
      summary: summary,
      write: write,
      complete: lifecycle != 'cancelled',
      reason: reason,
    );
  }

  /// Records the terminal state for [write] and composes the model text.
  Future<String> _terminate(
    _Live live, {
    required String lifecycle,
    required ResultStatus envelope,
    required String summary,
    required ResultWrite write,
    required bool complete,
    String? reason,
    bool composed = false,
    ResultPolicy? policy,
    bool notrunc = false,
    int? capacityTokens,
  }) async {
    final ResultDescriptor descriptor;
    var whole = complete;
    switch (write) {
      case ResultComplete(descriptor: final d):
        descriptor = d;
      case ResultProducerFailed(descriptor: final d):
        descriptor = d;
        whole = false;
      case ResultStorageFailed():
        return _storageFailure(live, write);
    }
    final file = File(
      p.join(store.sessionDir.path, resultsDirName, descriptor.sha256),
    );
    // Composed before the terminal record, so the record can carry the text
    // (design D4).
    final String composedText;
    try {
      composedText = composed && whole
          ? await file.readAsString()
          : await composeResult(
              live.tool,
              envelope,
              summary,
              descriptor,
              file,
              policy: policy,
              notrunc: notrunc,
              capacityTokens: capacityTokens,
            );
    } on ComposeError catch (e) {
      // A whole answer that does not fit settles as an error; nothing is cut
      // and the source it came from stays readable.
      if (!notrunc) rethrow;
      return _finishText(live, 'settled', ResultStatus.error, e.message, '');
    }
    final text = composedText + _diagLines(live);
    final model = await _storeModel(text);
    await _settle(
      live,
      [descriptor, ?model],
      {
        'status': lifecycle,
        'envelope': envelope.name,
        'summary': summary,
        'result': {'handle': descriptor.handle, 'complete': whole},
        'model': ?_modelRef(model),
        // Kept so a recomposition without the model text stays uncut.
        'notrunc': ?(notrunc ? true : null),
        'reason': ?reason,
        ...live.takeExtra(),
      },
    );
    live.terminal.complete(lifecycle);
    return text;
  }

  /// The tokens left in the window after the step that made [live]'s call:
  /// the window minus the `context.used` recorded on that step; null when the
  /// step or its window is not recorded (design D6).
  int? _capacityOf(_Live live) {
    final steps = writer.tree.get(SessionPath.parse('body/steps'));
    if (steps is! Map<String, Object?>) return null;
    for (final key in (steps.keys.toList()..sort()).reversed) {
      final step = steps[key];
      if (step is! Map<String, Object?>) continue;
      final output = step['output'];
      if (output is! List<Object?>) continue;
      final calling = output.any(
        (entry) => entry is Map<String, Object?> && entry['call'] == live.key,
      );
      if (!calling) continue;
      return switch (step['context']) {
        {'used': final int used, 'window': final int window} => window - used,
        _ => null,
      };
    }
    return null;
  }

  /// Stores the model [text]; null when it could not be stored, in which case
  /// the node has no `model` and the request builder recomposes the text.
  Future<ResultDescriptor?> _storeModel(String text) async {
    try {
      final write = await store.storeResult(Stream.value(utf8.encode(text)));
      return write is ResultComplete ? write.descriptor : null;
    } on Object {
      return null;
    }
  }

  Map<String, Object?>? _modelRef(ResultDescriptor? model) =>
      model == null ? null : {'handle': model.handle, 'complete': true};

  /// The one handle-less outcome: the result could not be stored.
  Future<String> _storageFailure(_Live live, ResultStorageFailed write) async {
    final text =
        composeStorageFailure(live.tool, write.error, write.bytesAccepted) +
        _diagLines(live);
    final model = await _storeModel(text);
    await _settle(
      live,
      [?model],
      {
        'status': 'failed',
        'envelope': 'error',
        'summary': 'storage failure',
        'reason': 'storage: ${write.error}',
        'accepted': write.bytesAccepted,
        'model': ?_modelRef(model),
        ...live.takeExtra(),
      },
    );
    live.terminal.complete('failed');
    return text;
  }

  String _diagLines(_Live live) =>
      [for (final (source, text) in live.diag) '\n[diag $source] $text'].join();

  /// Registers [descriptor], then appends the terminal [fields].
  ///
  /// When a rewind between the two removed the descriptor, the append is
  /// refused with `descriptors missing`; the descriptor is registered again
  /// and the same record retried under the same ownership guard.
  Future<void> _settle(
    _Live live,
    List<ResultDescriptor> descriptors,
    Map<String, Object?> fields,
  ) async {
    await _register(descriptors);
    await _seams.beforeSettle?.call(live.key);
    for (var attempt = 0; ; attempt++) {
      final outcome = await _guarded(live, fields);
      switch (outcome) {
        case Applied():
          return;
        case Refused(reason: 'descriptors missing')
            when descriptors.isNotEmpty && attempt < _maxSettleRetries:
          await _register(descriptors);
        case Refused(reason: 'stale'):
          _seams.onStale?.call(live.key);
          throw StaleCallError(live.key);
        case Refused():
          throw StateError(
            'the record for call ${live.key} was refused: $outcome',
          );
      }
    }
  }

  Future<void> _register(List<ResultDescriptor> descriptors) async {
    for (final descriptor in descriptors) {
      await _write(() => writer.recordResult(descriptor));
    }
  }

  /// Appends the non-terminal update [fields] under the ownership guard.
  Future<void> _update(_Live live, Map<String, Object?> fields) async {
    final outcome = await _guarded(live, fields);
    if (outcome is Refused) {
      _seams.onStale?.call(live.key);
      throw StaleCallError(live.key);
    }
  }

  /// Merges [fields] into the call node when this call still owns it: the
  /// node exists, carries this `attempt` and is not terminal.
  Future<GuardedOutcome> _guarded(_Live live, Map<String, Object?> fields) =>
      _write(
        () => writer.applyGuarded((read) {
          final node = read(live.path);
          if (node is! Map<String, Object?> ||
              node['attempt'] != live.attempt ||
              _terminalStatuses.contains(node['status'])) {
            return const GuardedRefusal('stale');
          }
          return GuardedAppend(
            JournalRecord(
              turn: writer.currentTurn,
              path: live.path,
              op: Op.merge,
              value: fields,
            ),
          );
        }),
      );

  Future<ScratchMutation> _mutateScratch(
    _Live live,
    String key,
    String? value,
  ) async {
    var decision = const ScratchMutation.refused('scratch mutation refused');
    final outcome = await _write(
      () => writer.applyGuarded((read) {
        final node = read(live.path);
        if (!identical(_live[live.key], live) ||
            node is! Map<String, Object?> ||
            node['attempt'] != live.attempt ||
            _terminalStatuses.contains(node['status'])) {
          return const GuardedRefusal('stale');
        }
        if (live.token.isCancelled) {
          decision = const ScratchMutation.refused('scratch call cancelled');
          return const GuardedRefusal('cancelled');
        }
        if (!validScratchKey(key)) {
          decision = const ScratchMutation.refused('invalid scratch key');
          return const GuardedRefusal('invalid key');
        }
        final ScratchState current;
        try {
          current = ScratchState.read(read('scratch'));
        } on ScratchStateError catch (error) {
          decision = ScratchMutation.refused(error.toString());
          return const GuardedRefusal('invalid scratch state');
        }
        if (value == null && !current.values.containsKey(key)) {
          decision = const ScratchMutation.accepted(
            'scratch key already absent (no-op)',
          );
          return const GuardedRefusal('no-op');
        }
        if (value != null) {
          final count = current.values.length;
          final proposedCount =
              count + (current.values.containsKey(key) ? 0 : 1);
          if (proposedCount > maxScratchKeys) {
            decision = ScratchMutation.refused(
              'scratch key limit $maxScratchKeys: current $count, proposed $proposedCount; unchanged',
            );
            return const GuardedRefusal('key limit');
          }
          // Count without an encoded copy before allocating presentation text.
          final proposedValue = scratchTokens(value);
          if (proposedValue > maxScratchValueTokens) {
            final oldValue = scratchTokens(current.values[key] ?? '');
            decision = ScratchMutation.refused(
              'scratch value limit $maxScratchValueTokens: current $oldValue, proposed $proposedValue; unchanged',
            );
            return const GuardedRefusal('value limit');
          }
          final proposed = {...current.values, key: value};
          final proposedSection = scratchTokens(renderScratch(proposed));
          if (proposedSection > maxScratchSectionTokens) {
            decision = ScratchMutation.refused(
              'scratch section limit $maxScratchSectionTokens: current ${current.tokens}, proposed $proposedSection; unchanged',
            );
            return const GuardedRefusal('section limit');
          }
        }
        // This synchronous decision is the cutoff. Never recheck cancellation
        // after flush or try to roll back a record that was successfully persisted.
        decision = ScratchMutation.accepted(
          value == null ? 'scratch key deleted' : 'scratch value set verbatim',
        );
        return GuardedAppend(
          JournalRecord(
            turn: writer.currentTurn,
            path: 'scratch/$key',
            op: value == null ? Op.del : Op.set,
            value: value == null ? null : {'value': value},
          ),
        );
      }),
    );
    if (outcome is Refused && outcome.reason == 'stale') {
      _seams.onStale?.call(live.key);
      throw StaleCallError(live.key);
    }
    return decision;
  }

  /// Records the `pending` node with the call's input; false when a node with
  /// this key already exists.
  Future<bool> _create(_Live live) async {
    final outcome = await _write(
      () => writer.applyGuarded((read) {
        if (read(live.path) != null) return const GuardedRefusal('exists');
        return GuardedAppend(
          JournalRecord(
            turn: writer.currentTurn,
            path: live.path,
            op: Op.set,
            value: {
              'tool': live.tool,
              'version': live.version,
              'callId': live.call.callId,
              'attempt': live.attempt,
              'input': live.input,
              'status': 'pending',
            },
          ),
        );
      }),
    );
    if (outcome is Applied) live.created = true;
    return outcome is Applied;
  }

  /// Runs a writer operation; a broken journal becomes the runtime's fatal
  /// error, which every later call then throws.
  Future<T> _write<T>(Future<T> Function() operation) async {
    try {
      return await writeGate.run(operation);
    } on StorageError catch (e) {
      _fatal ??= e;
      rethrow;
    } on SessionError catch (e) {
      if (e.reason == 'writer broken') {
        throw _fatal ??= const StorageError('the session writer is broken');
      }
      rethrow;
    }
  }

  /// Gives back a call's running slot, or its place in the queue, and hands
  /// freed slots to the waiting calls in arrival order.
  void _leave(_Live live) {
    _waiting.remove(live);
    if (live.holdsSlot) {
      live.holdsSlot = false;
      _running--;
    }
    while (_running < maxRunningCalls && _waiting.isNotEmpty) {
      final next = _waiting.removeFirst();
      next.holdsSlot = true;
      _running++;
      next.granted.complete();
    }
  }
}

final class _CallScratch implements ScratchMutator {
  _CallScratch(this.runtime, this.live);

  final ToolRuntime runtime;
  final _Live live;

  @override
  Future<ScratchMutation> set(String key, String value) =>
      runtime._mutateScratch(live, key, value);

  @override
  Future<ScratchMutation> delete(String key) =>
      runtime._mutateScratch(live, key, null);
}

/// What ended the wait of a running call.
sealed class _Step {
  const _Step();
}

final class _ToolDone extends _Step {
  const _ToolDone(this.outcome);

  final ToolOutcome outcome;
}

final class _Cancelled extends _Step {
  const _Cancelled();
}

final class _StoreEnded extends _Step {
  const _StoreEnded(this.write);

  final ResultWrite write;
}

/// The runtime's state for one live call.
final class _Live {
  _Live(this.call, this.key, {required this.stepTurn, this.selection})
    : attempt = _newAttempt();

  /// The selection of the exchange that made the call (design D11), or null
  /// outside an exchange.
  final ExchangeSelection? selection;
  final ToolCall call;
  final String key;
  final int? stepTurn;
  final String attempt;
  final CancelToken token = CancelToken();
  final Completer<void> granted = Completer<void>();
  final Completer<String> terminal = Completer<String>();
  final Map<String, Object?> extra = {};
  final List<(String, String)> diag = [];

  String tool = '';
  int version = 0;
  Object? input;
  bool holdsSlot = false;
  bool running = false;
  bool created = false;
  bool preCancelled = false;
  String? cancelReason;
  bool _diagTaken = false;

  String get path => 'body/calls/$key';

  /// The stage records and diagnostics not yet merged into the node.
  Map<String, Object?> takeExtra() {
    final out = <String, Object?>{...extra};
    extra.clear();
    if (diag.isNotEmpty && !_diagTaken) {
      _diagTaken = true;
      out['diag'] = [
        for (final (source, text) in diag) {'source': source, 'text': text},
      ];
    }
    return out;
  }
}

String _newAttempt() {
  final random = Random.secure();
  return List.generate(16, (_) => random.nextInt(16).toRadixString(16)).join();
}
