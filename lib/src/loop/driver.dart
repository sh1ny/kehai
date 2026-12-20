/// The exchange driver: one running exchange, its steps and their tool calls
/// (design D2, D5, D9, D10, D17).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import '../config/effort.dart';
import '../config/user_config.dart';
import '../provider/provider.dart';
import '../provider/chatgpt_request.dart';
import '../session/path.dart';
import '../session/record.dart';
import '../session/requests.dart';
import '../session/writer.dart';
import '../session/tree.dart';
import '../tools/runtime.dart';
import '../workspace/inventory.dart';
import '../workspace/vcs_collector.dart';
import '../workspace/workspace_perception.dart';
import '../workspace/load.dart';
import 'compaction_state.dart';
import 'instructions.dart';
import 'request_builder.dart';
import 'retry.dart';
import 'selection.dart';
import 'sensorium.dart';
import 'steering.dart';

/// The most steps one exchange runs (design D10).
const int maxSteps = 200;

/// The step failure reason when a response passed the provider's output limit.
const String stepOutputLimitReason = 'step output limit (4 MiB)';

const String _outputLimitCode = 'response_output_limit';

/// The context window of [model]: the user configuration's override, else the
/// window the backend lists, else null (design D9).
int? resolveContextWindow(
  UserConfig config,
  String model,
  List<ModelInfo> models,
) =>
    config.contextWindows[model] ??
    models.where((m) => m.id == model).firstOrNull?.contextWindow;

/// A fragment of the streaming response, for display only.
///
/// What the step commits is its `output`; these are never recorded.
final class StreamDelta {
  /// Creates a delta of the step at journal [turn]; [kind] is `text` or
  /// `reasoning`.
  const StreamDelta(this.turn, this.kind, this.delta);

  /// The journal turn of the step.
  final int turn;

  /// `text` or `reasoning`.
  final String kind;

  /// The fragment.
  final String delta;
}

/// How an exchange ended.
final class ExchangeResult {
  /// Creates a result for the exchange node [exchange].
  const ExchangeResult(this.exchange, this.state, [this.reason]);

  /// The exchange node key, such as `x-00000001`.
  final String exchange;

  /// `done`, `cancelled`, `stopped` or `failed`.
  final String state;

  /// Why it did not end `done`, or null.
  final String? reason;
}

/// What [ExchangeDriver.submit] decided.
sealed class SubmitOutcome {
  const SubmitOutcome();
}

/// The prompt was admitted and its exchange is running.
final class SubmitAdmitted extends SubmitOutcome {
  /// Creates the outcome; [done] completes when the exchange has ended.
  ///
  /// [done] fails with the writer's `StorageError` when the journal broke.
  const SubmitAdmitted(this.exchange, this.done);

  /// The exchange node key.
  final String exchange;

  /// Completes with the end of the exchange.
  final Future<ExchangeResult> done;
}

/// The request id was admitted before with the same content; nothing runs.
final class SubmitDuplicate extends SubmitOutcome {
  /// Creates the outcome from the recorded request node.
  const SubmitDuplicate(this.state, this.node);

  /// The recorded state of the request.
  final String state;

  /// The recorded request node.
  final Map<String, Object?> node;
}

/// The request id was admitted before with different content.
final class SubmitCollision extends SubmitOutcome {
  /// Creates the outcome for [id].
  const SubmitCollision(this.id);

  /// The colliding id.
  final String id;
}

/// The client's journal turn is not the session's.
final class SubmitStale extends SubmitOutcome {
  /// Creates the outcome; [turn] is the session's current turn.
  const SubmitStale(this.turn);

  /// The session's current journal turn.
  final int turn;
}

/// Another exchange is running; nothing was recorded.
final class SubmitBusy extends SubmitOutcome {
  /// Creates the outcome.
  const SubmitBusy();
}

/// The prompt was refused before admission; nothing was recorded.
final class SubmitRefused extends SubmitOutcome {
  /// Creates the outcome with the user-facing [message].
  const SubmitRefused(this.message);

  /// Why the prompt was refused, such as `unknown command /x; start with //
  /// to send it as text`.
  final String message;
}

/// Pause points that make races deterministic in tests.
final class DriverSeams {
  /// Creates seams; every callback is optional.
  const DriverSeams({
    this.beforeStepCommit,
    this.afterStepCommit,
    this.sleep,
    this.attachQueued,
    this.beforeAttach,
  });

  /// Runs with the step's turn before its completion record is written.
  final Future<void> Function(int turn)? beforeStepCommit;

  /// Runs with the step's turn after its completion record was written and
  /// before its calls are submitted.
  final Future<void> Function(int turn)? afterStepCommit;

  /// Waits [delay] before a retry; a test substitutes a fake clock. The wait
  /// still ends at once on interrupt.
  final Future<void> Function(Duration delay)? sleep;

  /// Runs synchronously with the step's turn right after a steered step's
  /// attachment entered the write gate (design D12).
  final void Function(int turn)? attachQueued;

  /// Runs with the step's turn after a steered step's request was built and
  /// before its attachment enters the write gate.
  final Future<void> Function(int turn)? beforeAttach;
}

const String _staleAdmission = 'stale';

/// Drives the exchanges of one session, one at a time.
///
/// Every writer operation of the driver passes the runtime's [WriteGate]
/// (design D17).
final class ExchangeDriver {
  /// Creates a driver for [writer] and [runtime] that sends requests for
  /// [model] to [provider].
  ///
  /// [contextWindow] is backend metadata; ChatGPT-account capacity is resolved
  /// separately from route-qualified configuration.
  /// [_onRequestCaptured] is an optional test barrier after request capture.
  ExchangeDriver({
    required this.writer,
    required this.runtime,
    required this.provider,
    required String model,
    int? contextWindow,
    DateTime Function()? clock,
    this._onRequestCaptured,
    this.retryPolicy = const BoundedRetry(),
    this.seams = const DriverSeams(),
    this.childRole,
    String? effort,
    this.models = const [],
  }) : selection = EngineSelection(model: model, effort: effort),
       _startWindow = (model, contextWindow),
       _clock = clock ?? DateTime.now {
    // A rewind is refused at its queue head while the driver is busy
    // (design D12).
    writer.rewindGuards.add(() => _busy);
  }

  /// The session writer.
  final SessionWriter writer;

  /// The tool runtime of the same session.
  final ToolRuntime runtime;

  /// The model provider.
  final ModelProvider provider;

  /// The models the backend listed, which `select` may choose from. Empty
  /// means only the startup model.
  final List<ModelInfo> models;

  /// The engine's current selection (design D11).
  final EngineSelection selection;

  /// The startup model and the backend window passed with it.
  final (String, int?) _startWindow;

  /// The running exchange's copy of the selection, or null when idle.
  ExchangeSelection? _running;

  ExchangeSelection get _active => _running ?? selection.snapshot;

  /// The model slug sent in requests: the running exchange's, else the
  /// current selection's.
  String get model => _active.model;

  /// The reasoning effort of the running exchange, else the current
  /// selection's; null for the provider default.
  String? get effort => _active.effort;

  /// The context window in tokens, or null when unknown.
  int? get contextWindow => capacity.contextWindow;

  /// The effective route capacity and its distinct raw metadata/provenance.
  RouteCapacity get capacity => capacityFor(model);

  /// The effective capacity of [model] on this route: the user's
  /// configuration, else the backend's metadata (ADR 0015).
  RouteCapacity capacityFor(String model) => runtime.config.resolveCapacity(
    provider.id,
    'chatgpt-account',
    model,
    backendContextWindow: model == _startWindow.$1
        ? _startWindow.$2
        : models.where((m) => m.id == model).firstOrNull?.contextWindow,
  );

  /// Decides whether a failed request is sent again.
  final RetryPolicy retryPolicy;

  /// Test pause points.
  final DriverSeams seams;

  /// The role of a child engine, captured in the tree with each exchange's
  /// context (design D4, D8), or null outside a child.
  final ChildRole? childRole;
  final DateTime Function() _clock;
  final Future<void> Function()? _onRequestCaptured;
  late final VcsCollector _vcsCollector = VcsCollector(trust: runtime.vcsTrust);
  final Map<ExchangeSelection, RequestBuilder> _builders = {};

  RequestBuilder get _builder => _builderFor(_active);

  RequestBuilder _builderFor(ExchangeSelection chosen) =>
      _builders[chosen] ??= _newBuilder(chosen.model, chosen.effort);

  RequestBuilder _newBuilder(String model, String? effort) {
    final capacity = capacityFor(model);
    final compaction = runtime.config.effectiveCompaction(
      provider.id,
      'chatgpt-account',
      model,
    );
    return RequestBuilder(
      sessionDir: writer.sessionDir,
      model: model,
      effort: effort,
      providerId: provider.id,
      nativeCompaction: compaction.strategy == CompactionStrategy.providerNative
          ? NativeCompactionPolicy(threshold: compaction.threshold)
          : null,
      workspaceName: p.basename(runtime.workspace.path),
      tools: runtime.specs,
      estimateRequest: (request) => provider.estimate(request).tokens,
      window: capacity.contextWindow,
      windowEstimated: capacity.source == 'user-configured estimate',
      sensoriumMaxTokens: runtime.config.sensorium.maxTokens,
      compactionThreshold: compaction.threshold,
      legacyWindowIgnored: capacity.migrationNotice != null,
      clock: _clock,
      onCaptured: _onRequestCaptured,
      workspacePerception: WorkspacePerception(
        root: runtime.workspace.path,
        observer: _vcsCollector,
        mutations: runtime.mutations,
        backend: runtime.config.vcs.backend,
        deadline: Duration(
          milliseconds: runtime.config.sensorium.collectorDeadlineMs,
        ),
      ),
    );
  }

  /// The model the selected compaction boundary of [tree] was made under,
  /// when it is not [model]; null when there is no boundary or it matches.
  String? compactedUnder(SessionTree tree, String model) {
    final boundary = _builderFor(selection.snapshot).selectedBoundary(tree);
    if (boundary == null) return null;
    final step = tree.get(
      SessionPath.parse('body/steps/${boundary.split(':').first}'),
    );
    if (step is! Map<String, Object?>) return null;
    final lineage = step['lineage'];
    final under = lineage is Map<String, Object?> && lineage['model'] is String
        ? lineage['model']! as String
        : step['model'] is String
        ? step['model']! as String
        : null;
    return under == null || under == model ? null : under;
  }

  /// The refusal for running [model] on the committed history of [tree],
  /// or null when it fits.
  String? _modelRefusal(SessionTree tree, String model) {
    final under = compactedUnder(tree, model);
    return under == null
        ? null
        : 'cannot switch model: history is compacted under $under; '
              'start a new session';
  }

  /// Changes the selection the next exchange admitted runs with (design
  /// D11). An absent [model] keeps the model; [effort] applies only when
  /// [setEffort] is true, and null selects the provider default.
  SelectOutcome select({
    String? model,
    bool setEffort = false,
    String? effort,
  }) {
    if (setEffort && effort != null && !isValidEffort(effort)) {
      return SelectRefused('effort must be one of: ${effortValues.join(', ')}');
    }
    if (model != null && model != selection.model) {
      if (_busy) {
        return const SelectRefused('cannot switch model while a turn runs');
      }
      final listed = models.isEmpty
          ? model == _startWindow.$1
          : models.any((m) => m.id == model);
      if (!listed) return SelectRefused('model $model is not available');
      final refusal = _modelRefusal(writer.tree, model);
      if (refusal != null) return SelectRefused(refusal);
    } else if (model != null && _busy) {
      return const SelectRefused('cannot switch model while a turn runs');
    }
    if (model != null) selection.model = model;
    if (setEffort) selection.effort = effort;
    selection.selection++;
    return SelectAccepted(selection.snapshot, selection.selection);
  }

  final StreamController<StreamDelta> _deltas = StreamController.broadcast(
    sync: true,
  );
  bool _busy = false;

  /// The running exchange's steers, or null when idle.
  SteerQueue? _steers;

  /// The context key of the running exchange, or null when idle.
  String? _contextKey;

  /// The running exchange's cancel token, or null when idle.
  CancelToken? _token;

  /// The ephemeral stream deltas of the running step.
  Stream<StreamDelta> get deltas => _deltas.stream;

  /// Whether an exchange is running.
  bool get busy => _busy;

  /// Whether a `steer` for the running exchange can still be admitted: false
  /// when idle and once the exchange closed to steers at its end decision
  /// (design D12).
  bool get acceptingSteers => _steers?.closed == false;

  /// The running exchange's cancel token, or null when idle.
  CancelToken? get exchangeToken => _token;

  /// Reconstructs scalar status from a committed snapshot and current inputs.
  ///
  /// This neither appends journal state nor makes provider requests. Opaque
  /// contents and raw server errors are never included in this projection.
  ///
  /// [chosen] is the selection the status is computed for; by default the
  /// current one.
  Future<Map<String, Object?>> compactionStatus(
    SessionTree tree,
    int turn, {
    ExchangeSelection? chosen,
  }) async {
    final sel = chosen ?? selection.snapshot;
    final model = sel.model;
    final capacity = capacityFor(model);
    final builder = _builderFor(sel);
    final (contextKey, value) = _contextSnapshot();
    tree = SessionTree.fromJson(tree.toJson());
    tree.apply(
      JournalRecord(
        turn: turn,
        path: 'body/contexts/$contextKey',
        op: Op.set,
        value: value,
      ),
    );
    final lineage = builder.requestLineage(tree, contextKey: contextKey);
    final policy = runtime.config.effectiveCompaction(
      provider.id,
      'chatgpt-account',
      model,
    );
    final boundary = builder.selectedBoundary(tree);
    final evidence = CompactionState.fold(tree, lineage, policy, boundary);
    final native = policy.strategy == CompactionStrategy.providerNative;
    BuiltRequest? built;
    var continuity = 'compatible';
    Map<String, Object?> perception = {'state': 'available'};
    try {
      built = await builder.build(
        tree,
        turn: turn + 1,
        contextKey: contextKey,
        sourceOffset: writer.committedLength,
      );
    } on SensoriumCompositionError catch (error) {
      // Scratch validation can fail before the boundary lineage is checked.
      if (error.code == 'scratch_state') continuity = 'unknown';
      perception = {
        'state': 'unavailable',
        'code': error.code,
        'message': error.message,
      };
    } on StateError catch (e) {
      // Do not expose arbitrary exception text from history or result files.
      continuity = e.message.startsWith('incompatible continuity')
          ? 'incompatible continuity'
          : 'projection unavailable; reopen to recover or start a new session';
      perception = {'state': 'unavailable'};
    }
    final calibration = native && boundary != null && built?.used == null;
    return {
      'provider': provider.id,
      'route': 'chatgpt-account',
      'model': model,
      'instructions': lineage['instructions'],
      'tools': lineage['tools'],
      'strategy': policy.strategy.wireName,
      'threshold': policy.threshold,
      'strategySource': policy.strategySource,
      'thresholdSource': policy.thresholdSource,
      'capability': native ? evidence.state : 'disabled',
      'capabilityReason': native
          ? evidence.reason
          : 'native compaction disabled',
      'boundary': boundary,
      'continuity': continuity,
      'window': capacity.contextWindow,
      'windowSource': capacity.source,
      'windowConfigPath': capacity.configPath,
      'backendWindow': capacity.backendContextWindow,
      'legacyWindowHint': capacity.legacyHint,
      'migrationNotice': capacity.migrationNotice,
      'used': built?.used,
      'perception': perception,
      'budgetQuality':
          built?.quality ??
          (perception['code'] != null
              ? 'unknown; perception blocked'
              : 'unknown; continuity blocked'),
      'retained': built?.retained,
      'calibration': !native
          ? 'disabled'
          : perception['state'] != 'available' || continuity != 'compatible'
          ? 'blocked'
          : !calibration
          ? 'not needed'
          : evidence.calibrationConsumed
          ? 'consumed'
          : 'available',
      'previousNativeStop': compactionStopReason(tree, lineage),
      'recoveryNotice': compactionRecoveryNotice(tree, lineage),
    };
  }

  /// The reason a cancelled exchange records: `user` unless shut down.
  String _cancelReason = 'user';

  /// Interrupts the running exchange; returns whether one was running.
  ///
  /// It cancels the exchange token, which aborts the provider stream and any
  /// retry wait and links every call admitted from now on, then cancels the
  /// calls live at this moment and awaits them. The exchange records its own
  /// end. Background jobs are untouched; idle, nothing is recorded.
  Future<bool> interrupt() async {
    final token = _token;
    if (token == null) return false;
    token.cancel();
    await runtime.cancelTurn();
    return true;
  }

  /// Cancels the running exchange for engine shutdown, so its step and end
  /// carry reason `shutdown`. The caller cancels the live calls itself.
  void cancelForShutdown() {
    _cancelReason = 'shutdown';
    _token?.cancel();
  }

  /// Records every step and exchange a dead engine left `running` as
  /// `cancelled` with reason `interrupted`, one `merge` each, and returns how
  /// many exchanges it finalized (design D5).
  ///
  /// Nothing is sent to the provider and no call is run again; the calls and
  /// jobs of the dead engine were finalized by `ToolRuntime.attach`. A session
  /// whose exchanges all ended records nothing. Call it before the first
  /// `submit`.
  Future<int> finalizeUnfinished() async {
    for (final key in _runningKeys('body/steps')) {
      await _apply(
        JournalRecord(
          turn: writer.currentTurn,
          path: 'body/steps/$key',
          op: Op.merge,
          value: _interrupted,
        ),
      );
    }
    final exchanges = _runningKeys('body/exchanges');
    for (final key in exchanges) {
      await _apply(
        JournalRecord(
          turn: writer.currentTurn,
          path: 'body/exchanges/$key',
          op: Op.merge,
          value: {..._interrupted, 'last': writer.currentTurn},
        ),
      );
    }
    return exchanges.length;
  }

  /// The keys under [path] whose nodes are `running`, in key order.
  List<String> _runningKeys(String path) {
    final nodes = writer.tree.get(SessionPath.parse(path));
    if (nodes is! Map<String, Object?>) return const [];
    return [
      for (final key in nodes.keys.toList()..sort())
        if (nodes[key] case {'state': 'running'}) key,
    ];
  }

  /// Closes the delta stream and the owned workspace collector.
  Future<void> close() async {
    await _deltas.close();
    await _vcsCollector.close();
  }

  /// Submits the prompt [text] as request [id], typed against journal [turn].
  ///
  /// A known id answers with its recorded state or a collision whatever the
  /// turn. Otherwise a running exchange refuses with [SubmitBusy], a turn other
  /// than the session's with [SubmitStale], and nothing is recorded. The
  /// fingerprint covers the id and the text, not the turn, so a resend after
  /// the client saw a newer turn is still the same request.
  ///
  /// For a new id a leading `/name` is expanded before admission (design D7):
  /// the exchange's prompt is the expansion and its `command` records what was
  /// typed. An unknown or non-user-invocable name, or a file that cannot be
  /// loaded, answers [SubmitRefused] with nothing recorded. A leading `//` is
  /// sent as the text without its first slash. A known id is never expanded
  /// again.
  Future<SubmitOutcome> submit({
    required String id,
    required String text,
    required int turn,
  }) async {
    final fingerprint = sha256
        .convert(
          utf8.encode(jsonEncode({'id': id, 'text': text, 'type': 'submit'})),
        )
        .toString();
    final known =
        writer.tree.get(SessionPath.parse('meta/requests/$id')) != null;
    var expanded = _Expanded(text);
    if (!known) {
      if (_busy) return const SubmitBusy();
      // Busy before every check, so a rewind reaching its queue head from
      // here on is refused (design D12); each refusal clears it.
      _busy = true;
      final current = writer.currentTurn;
      if (turn != current) {
        _busy = false;
        return SubmitStale(current);
      }
      final refusal = _modelRefusal(writer.tree, selection.model);
      if (refusal != null) {
        _busy = false;
        return SubmitRefused(refusal);
      }
      try {
        expanded = _expand(text);
      } on LoadFailure catch (e) {
        _busy = false;
        return SubmitRefused(e.message);
      } on Object {
        _busy = false;
        rethrow;
      }
    }
    final Admission admission;
    final chosen = selection.snapshot;
    try {
      // The selection and the turn are checked again in the admission's own
      // decision at the queue head (design D11): a rewind committed since
      // the checks above is seen there.
      admission = await _gated(
        () => writer.admit(
          id,
          fingerprint,
          check: known
              ? null
              : () =>
                    _modelRefusal(writer.tree, chosen.model) ??
                    (writer.currentTurn != turn ? _staleAdmission : null),
        ),
      );
    } on RequestCollision {
      if (!known) _busy = false;
      return SubmitCollision(id);
    } on AdmissionRefused catch (e) {
      _busy = false;
      return e.reason == _staleAdmission
          ? SubmitStale(writer.currentTurn)
          : SubmitRefused(e.reason);
    } on Object {
      if (!known) _busy = false;
      rethrow;
    }
    if (!admission.isNew) {
      if (!known) _busy = false;
      return SubmitDuplicate(admission.state, admission.node ?? const {});
    }
    final first = writer.currentTurn + 1;
    _running = chosen;
    final steers = _steers = SteerQueue(_exchangeKey(first), id);
    // The exchange goes idle itself right after its completion record; this
    // covers an exchange that threw, and never touches a later one.
    final done = _exchange(id, expanded, first, steers).whenComplete(() {
      if (identical(_steers, steers)) _idle();
    });
    done.ignore();
    return SubmitAdmitted(steers.exchange, done);
  }

  void _idle() {
    _busy = false;
    _token = null;
    _running = null;
    _steers = null;
  }

  /// Steers the running exchange with [text] as request [id] (design D12).
  ///
  /// [exchange] and [request] name the exchange and the submit that started
  /// it. A known id answers from its record first: [SteerDuplicate] or
  /// [SteerCollision]. A new id is refused with [SteerRefused] and nothing
  /// recorded when no exchange runs or it is closed to steers, when another
  /// exchange runs, or when the queue is full; otherwise it is reserved and
  /// admitted. A writer that is closed or broken throws its `SessionError`.
  Future<SteerOutcome> steer({
    required String id,
    required String text,
    required String exchange,
    required String request,
  }) async {
    final fingerprint = sha256
        .convert(
          utf8.encode(
            jsonEncode({
              'exchange': exchange,
              'id': id,
              'request': request,
              'text': text,
              'type': 'steer',
            }),
          ),
        )
        .toString();
    if (writer.tree.get(SessionPath.parse('meta/requests/$id')) != null) {
      try {
        final known = await _gated(
          () => writer.admit(
            id,
            fingerprint,
            check: () => 'idle: no exchange is running',
          ),
        );
        return SteerDuplicate(known.state, known.node!);
      } on RequestCollision {
        return SteerCollision(id);
      } on AdmissionRefused catch (e) {
        return SteerRefused(e.reason);
      }
    }
    final queue = _steers;
    if (queue == null || queue.closed) {
      return const SteerRefused('idle: no exchange is running');
    }
    if (queue.exchange != exchange || queue.request != request) {
      return SteerRefused('stale: ${queue.exchange} is running');
    }
    final refusal = queue.refusal(text);
    if (refusal != null) return SteerRefused(refusal);
    final entry = queue.reserve(id, text);
    try {
      final admission = await _gated(
        () => writer.admit(
          id,
          fingerprint,
          details: {
            'kind': 'steer',
            'exchange': exchange,
            'request': request,
            'text': text,
            'order': entry.order,
          },
          drop: () {
            final node = writer.tree.get(
              SessionPath.parse('body/exchanges/$exchange'),
            );
            return node is Map<String, Object?> &&
                    node['state'] == 'running' &&
                    node['request'] == request
                ? null
                : droppedReason('stale exchange');
          },
        ),
      );
      if (admission.isNew && admission.dropped == null) {
        queue.admit(entry);
        return const SteerAdmitted();
      }
      queue.removeAll([entry]);
      if (admission.isNew) return SteerDropped(admission.dropped!);
      return SteerDuplicate(admission.state, admission.node!);
    } on RequestCollision {
      queue.removeAll([entry]);
      return SteerCollision(id);
    } on Object {
      queue.removeAll([entry]);
      rethrow;
    }
  }

  /// Records `dismissed: true` on dropped steer [request]; returns false
  /// when it is not a dropped steer (design D12).
  Future<bool> dismiss(String request) => _gated(() => writer.dismiss(request));

  Future<ExchangeResult> _exchange(
    String requestId,
    _Expanded prompt,
    int first,
    SteerQueue steers,
  ) async {
    final key = _exchangeKey(first);
    final token = _token = CancelToken();
    _cancelReason = 'user';
    await _apply(
      JournalRecord(
        turn: first,
        path: 'body/exchanges/$key',
        op: Op.set,
        value: {
          'request': requestId,
          'prompt': prompt.text,
          'command': ?prompt.command,
          'state': 'running',
          'first': first,
        },
      ),
    );
    await _captureContext(key, first);
    var turn = first;
    var steps = 0;
    // Whether the next step follows calls (a mandatory follow-up) rather
    // than an answer that a steer keeps going.
    var afterCalls = false;
    // Whether the next step may carry steers; false for the unsteered
    // follow-up after a rejected candidate.
    var steerable = false;
    _End end;
    while (true) {
      final outcome = await _step(
        turn,
        key,
        token,
        steers: steerable ? steers : null,
        afterCalls: afterCalls,
      );
      if (outcome is _Rejected) {
        // No step was created: its steers are dropped, and the decision
        // goes on as if none were queued (design D12).
        await _dropSteers(
          steers,
          outcome.members,
          droppedReason('request too large (${outcome.guard})'),
          token,
        );
        if (token.isCancelled) {
          end = _End('cancelled', _cancelReason);
          break;
        }
        if (afterCalls) {
          steerable = false;
          turn = writer.currentTurn + 1;
          continue;
        }
        end = const _End('done', null);
        break;
      }
      steps++;
      if (outcome is _End) {
        end = outcome;
        break;
      }
      if (token.isCancelled) {
        end = _End('cancelled', _cancelReason);
        break;
      }
      afterCalls = outcome is _Continue;
      if (!afterCalls) {
        // An answer: another step runs only for an admitted steer. Wait
        // for reservations, then decide in one synchronous step.
        await steers.settled();
        while (steers.hasReserved) {
          await steers.settled();
        }
        if (token.isCancelled) {
          end = _End('cancelled', _cancelReason);
          break;
        }
        if (steers.admitted.isEmpty) {
          steers.closed = true;
          end = const _End('done', null);
          break;
        }
      }
      if (steps >= maxSteps) {
        end = _End('stopped', 'step limit ($maxSteps)', drop: 'step limit');
        break;
      }
      steerable = true;
      turn = writer.currentTurn + 1;
    }
    if (end.stale) {
      // The attachment found the exchange stopped: no end record, and the
      // writer already dropped its steers (design D12).
      await _gated(
        () => writer.complete(requestId, {
          'exchange': key,
          'state': 'cancelled',
          'reason': 'stale exchange',
        }),
      );
      _idle();
      return ExchangeResult(key, 'cancelled', 'stale exchange');
    }
    // Close to steers, wait for open reservations and drop what is queued
    // before the end record; an interrupt meanwhile cancels the rest.
    steers.closed = true;
    while (steers.hasReserved) {
      await steers.settled();
    }
    await _dropSteers(
      steers,
      steers.admitted,
      droppedReason(
        end.drop ?? (end.state == 'done' ? 'exchange ended' : end.state),
      ),
      token,
    );
    if (token.isCancelled && end.state != 'cancelled') {
      end = _End('cancelled', _cancelReason);
    }
    await _applyForExchange(
      key,
      JournalRecord(
        turn: writer.currentTurn,
        path: 'body/exchanges/$key',
        op: Op.merge,
        value: {
          'state': end.state,
          'reason': ?end.reason,
          'last': writer.currentTurn,
        },
      ),
    );
    await _gated(
      () => writer.complete(requestId, {'exchange': key, 'state': end.state}),
    );
    // Ready for the next submit in the same synchronous step (design D14).
    _idle();
    return ExchangeResult(key, end.state, end.reason);
  }

  /// Records each of [members] `failed` with [reason], in order; once
  /// [token] fires, the rest get `dropped: cancelled` (design D12).
  Future<void> _dropSteers(
    SteerQueue steers,
    List<SteerEntry> members,
    String reason,
    CancelToken token,
  ) async {
    for (final entry in members) {
      final why = token.isCancelled ? droppedReason('cancelled') : reason;
      await _gated(() => writer.dropIfAdmitted(entry.id, why));
      steers.removeAll([entry]);
    }
  }

  /// Expands a leading `/name` of [text] (design D7); throws a [LoadFailure]
  /// to refuse it.
  _Expanded _expand(String text) {
    if (text.startsWith('//')) return _Expanded(text.substring(1));
    final match = RegExp(r'^/(\S+)').firstMatch(text);
    if (match == null) return _Expanded(text);
    final name = match[1]!;
    final rest = text.substring(match.end);
    final newline = rest.indexOf('\n');
    final first = (newline < 0 ? rest : rest.substring(0, newline)).trim();
    final more = newline < 0 ? '' : rest.substring(newline + 1);
    final args = more.isEmpty
        ? first
        : first.isEmpty
        ? more
        : '$first\n$more';

    final home = runtime.kehaiHome ?? _noHome;
    final view = loadWorkspace(
      workspace: runtime.workspace.path,
      kehaiHome: home,
    );
    final entry = view.slashCommands.where((e) => e.name == name).firstOrNull;
    if (entry == null) {
      throw LoadFailure(
        view.skill(name) != null
            ? '$name is not a user command'
            : 'unknown command /$name; start with // to send it as text',
      );
    }
    final LoadedText loaded;
    if (entry.command case final command?) {
      loaded = loadFile(
        root: view.root,
        path: command.path,
        kehaiHome: home,
        name: name,
        kind: 'command',
        arguments: args,
      );
    } else {
      final skill = entry.skill!;
      loaded = loadFile(
        root: view.root,
        path: skill.file,
        kehaiHome: home,
        name: name,
        kind: 'skill',
        arguments: args,
        baseDir: skill.directory,
      );
    }
    return _Expanded(loaded.text, {
      'name': name,
      'args': args,
      'source': loaded.source,
      'sha256': sha256.convert(utf8.encode(loaded.text)).toString(),
    });
  }

  (String, Map<String, Object?>) _contextSnapshot() {
    final loaded = loadWorkspace(
      workspace: runtime.workspace.path,
      kehaiHome: runtime.kehaiHome ?? _noHome,
    );
    final role = childRole;
    final value = <String, Object?>{
      'text': loaded.contextText,
      'files': [
        for (final f in loaded.files)
          {'path': f.path, 'bytes': f.size, 'truncated': f.truncated},
      ],
      'skills': loaded.skills.length,
      'role': ?role?.toJson(),
      'problems': [
        for (final problem in loaded.problems)
          {'path': problem.path, 'reason': problem.reason},
      ],
    };
    // The key covers everything stored, not the text alone: a problem that
    // appears or goes away without changing the text (an unreadable file, a
    // broken skill) is another context, so no exchange reuses stale
    // diagnostics. The role is part of it too: another role digest is
    // another context.
    final contextKey = sha256
        .convert(utf8.encode(jsonEncode(value)))
        .toString()
        .substring(0, 16);
    return (contextKey, value);
  }

  /// Captures the current workspace inputs for the admitted exchange.
  Future<void> _captureContext(String exchange, int first) async {
    final (contextKey, value) = _contextSnapshot();
    final stored = writer.tree.get(
      SessionPath.parse('body/contexts/$contextKey'),
    );
    if (stored == null) {
      await _applyForExchange(
        exchange,
        JournalRecord(
          turn: first,
          path: 'body/contexts/$contextKey',
          op: Op.set,
          value: value,
        ),
      );
    }
    await _applyForExchange(
      exchange,
      JournalRecord(
        turn: first,
        path: 'body/exchanges/$exchange',
        op: Op.merge,
        value: {'context': contextKey},
      ),
    );
    _contextKey = contextKey;
  }

  /// Runs one step; returns [_End] when the exchange ends with it, else
  /// [_Continue] after its calls are all terminal.
  ///
  /// With [steers], the step carries the admitted steers captured with its
  /// build snapshot (design D12): its request is built and guarded before
  /// the step record, and the record is appended by the writer's attachment
  /// with them, or [_Rejected] is returned and no step exists. After an
  /// answer ([afterCalls] false) a rejection closes the exchange to steers.
  Future<_StepOutcome> _step(
    int turn,
    String exchange,
    CancelToken token, {
    SteerQueue? steers,
    bool afterCalls = false,
  }) async {
    final policy = runtime.config.effectiveCompaction(
      provider.id,
      'chatgpt-account',
      model,
    );
    var members = const <SteerEntry>[];
    if (steers != null) {
      while (steers.hasReserved) {
        await steers.settled();
      }
      if (token.isCancelled) return _End('cancelled', _cancelReason);
      // Membership is fixed here, in the same synchronous step as the
      // build's snapshot below.
      members = steers.admitted;
    }
    final steered = members.isNotEmpty;
    final record = JournalRecord(
      turn: turn,
      path: _stepPath(turn),
      op: Op.set,
      value: {
        'exchange': exchange,
        'model': model,
        'effort': effort,
        'lineage': _builder.requestLineage(writer.tree),
        'policy': {
          'strategy': policy.strategy.wireName,
          'threshold': policy.threshold,
          'strategySource': policy.strategySource,
          'thresholdSource': policy.thresholdSource,
        },
        'instructions': InstructionsIdentity(
          instructionsVersion,
          _contextKey,
          childRole?.digest ?? _builder.roleDigest,
        ).toJson(),
        'state': 'running',
        'attempts': 0,
      },
    );
    if (!steered) {
      final started = await _applyForExchange(exchange, record);
      if (!started) return _End('cancelled', _cancelReason);
    }
    final BuiltRequest built;
    try {
      built = await _builder.build(
        writer.tree,
        turn: turn,
        sourceOffset: writer.committedLength,
        steers: [for (final m in members) m.text],
      );
    } on SensoriumCompositionError catch (e) {
      return _buildFailed(turn, exchange, token, record, steered, e.message);
    } on StateError catch (e) {
      return _buildFailed(turn, exchange, token, record, steered, e.message);
    }
    if (steered) {
      // Cancellation wins over the steering decision (design D12).
      if (token.isCancelled) return _End('cancelled', _cancelReason);
    } else if (!_ownsCurrentStep(turn, exchange) || token.isCancelled) {
      return _cancelStep(turn, exchange);
    } else {
      await _mergeStep(turn, exchange, {'boundary': built.boundary});
    }
    final context = {
      'used': built.used,
      'window': ?contextWindow,
      'block': built.block,
      'estimated': true,
      'quality': built.quality,
      'retained': built.retained,
      'windowSource': capacity.source,
      'backendWindow': ?capacity.backendContextWindow,
      'legacyWindowHint': ?capacity.legacyHint,
      'migrationNotice': ?capacity.migrationNotice,
    };
    final native = policy.strategy == CompactionStrategy.providerNative;
    final evidence = CompactionState.fold(
      writer.tree,
      built.lineage,
      policy,
      built.boundary,
    );
    final calibration = native && built.boundary != null && built.used == null;
    context['calibration'] = calibration;
    String? nativeStop;
    if (native && evidence.state == 'unsupported') {
      nativeStop = evidence.reason;
    } else if ((native || steered) &&
        encodeChatGptBody(buildChatGptBody(built.request)) == null) {
      // A steered candidate runs the body check under every policy.
      nativeStop = 'serialized request exceeds 1 MiB';
    } else if (calibration && evidence.calibrationConsumed) {
      nativeStop = 'calibration allowance consumed';
    } else if (calibration && built.retained * 2 > policy.threshold) {
      nativeStop = 'retained-content calibration cap exceeded';
    } else if (native &&
        !calibration &&
        built.used! > (policy.threshold * 5 + 3) ~/ 4) {
      nativeStop = 'submission safety ceiling exceeded';
    }
    final overflow =
        built.overflow ||
        (built.used == null &&
            contextWindow != null &&
            built.retained > contextWindow!);
    if (steered) {
      final guard =
          nativeStop ?? (overflow ? _overflowMessage(built.used) : null);
      if (guard != null) {
        if (!afterCalls) steers!.closed = true;
        return _Rejected(members, guard);
      }
      await seams.beforeAttach?.call(turn);
      final attaching = _gated(
        () => writer.attachSteers(
          exchange: exchange,
          request: steers!.request,
          step: JournalRecord(
            turn: record.turn,
            path: record.path,
            op: Op.set,
            value: {
              ...record.value! as Map<String, Object?>,
              'boundary': built.boundary,
              'steers': [
                for (final m in members) {'request': m.id, 'text': m.text},
              ],
              if (calibration) 'calibration': true,
            },
          ),
          steers: [for (final m in members) m.id],
          cancelled: () => token.isCancelled,
        ),
      );
      seams.attachQueued?.call(turn);
      final attached = await attaching;
      switch (attached) {
        case AttachOutcome.cancelled:
          steers!.removeAll(steers.admitted);
          return _End('cancelled', _cancelReason);
        case AttachOutcome.stale:
          steers!.removeAll(steers.admitted);
          return const _End('cancelled', 'stale exchange', stale: true);
        case AttachOutcome.attached:
          steers!.removeAll(members);
      }
    }
    await _mergeStep(turn, exchange, {'capability': evidence.toJson()});
    if (nativeStop != null) {
      await _mergeStep(turn, exchange, {
        'state': 'failed',
        'reason': _nativeMessage(nativeStop),
        'nativeStop': nativeStop,
        'context': context,
      });
      return _End('stopped', _nativeMessage(nativeStop));
    }
    if (overflow) {
      final message = _overflowMessage(built.used);
      await _mergeStep(turn, exchange, {
        'state': 'failed',
        'reason': message,
        'context': context,
      });
      return _End('stopped', message);
    }

    final source = built.source!;
    // Local admission is durable before streaming, not proof of provider receipt.
    // Calibration consumption keeps its existing pre-submission cutoff.
    final admitted = await _mergeStep(
      turn,
      exchange,
      {
        'context': context,
        'sensorium': {
          'text': built.blockText,
          'tokens': built.block,
          // The cap the block was admitted under (design D23).
          'maxTokens': runtime.config.sensorium.maxTokens,
          'mode': 'full',
          'folds': [for (final fold in built.folds) fold.name],
          'source': {
            'turn': source.turn,
            'time': source.time.toIso8601String(),
            'offset': source.offset,
          },
          'vcs': built.perception!.metadata,
        },
        if (calibration) 'calibration': true,
      },
      admitting: token,
      minimumVcsSequence: built.perception!.baselineSequence,
    );
    if (!admitted) return _cancelStep(turn, exchange);
    var attempts = 0;
    _Streamed streamed;
    while (true) {
      // Recheck after admission's flush (and retry waits), without an await
      // between the live ownership/cancellation check and stream invocation.
      if (!_ownsCurrentStep(turn, exchange) || token.isCancelled) {
        return _cancelStep(turn, exchange);
      }
      attempts++;
      streamed = await _stream(built.request, turn, token);
      final failure = streamed.failure;
      if (failure == null || failure.kind == ProviderFailureKind.cancelled) {
        break;
      }
      if (calibration || (native && _fieldRejected(failure))) break;
      final delay = retryPolicy.delayFor(failure, attempts);
      if (delay == null) break;
      await _wait(delay, token);
      if (token.isCancelled) break;
    }

    final parts = streamed.ordered();
    final partial = parts.whereType<_TextPart>().map((t) => '${t.text}').join();
    final failure = streamed.failure;
    // The token is authoritative: a stream that ended or even completed after
    // the interrupt is a cancelled step, without a provider failure to say so.
    final cancelled =
        token.isCancelled || failure?.kind == ProviderFailureKind.cancelled;
    if (cancelled || failure != null) {
      final String state;
      final String reason;
      final _End end;
      if (cancelled) {
        state = 'cancelled';
        reason = _cancelReason;
        end = _End('cancelled', _cancelReason);
      } else if (native && _fieldRejected(failure!)) {
        state = 'failed';
        reason = 'context_management rejected';
        evidence.state = 'unsupported';
        evidence.reason = reason;
        end = _End('stopped', _nativeMessage(reason));
      } else if (failure!.kind == ProviderFailureKind.contextOverflow) {
        state = 'failed';
        reason = 'context overflow';
        end = _End('stopped', _overflowMessage(built.used));
      } else if (failure.kind == ProviderFailureKind.protocol &&
          failure.code == _outputLimitCode) {
        state = 'failed';
        reason = stepOutputLimitReason;
        end = const _End('failed', stepOutputLimitReason);
      } else {
        state = 'failed';
        reason = _failureReason(failure, attempts);
        end = _End('failed', reason);
      }
      await _mergeStep(turn, exchange, {
        'state': state,
        'reason': reason,
        'attempts': attempts,
        'capability': evidence.toJson(),
        if (native && evidence.state == 'unsupported')
          'nativeStop': evidence.reason,
        if (failure != null)
          'failure': {
            'kind': failure.kind.wire,
            'message': native && _fieldRejected(failure)
                ? 'context_management rejected'
                : failure.message,
            'status': ?failure.status,
            if (!(native && _fieldRejected(failure))) 'code': ?failure.code,
            'sent': failure.sent,
          },
        if (partial.isNotEmpty) 'partial': partial,
        if (streamed.usage case final usage?) 'usage': _usageJson(usage),
        'context': context,
      });
      return end;
    }

    String? completionStop;
    if (native) {
      if (parts.any((part) => part is _CompactionPart)) {
        evidence.state = 'observed-supported';
        evidence.reason = 'compaction item observed';
      } else if ((streamed.usage?.input ?? built.used ?? 0) >=
          policy.threshold) {
        evidence.state = 'unsupported';
        evidence.reason = streamed.usage?.input == null
            ? 'estimated input at threshold without compaction'
            : 'no compaction item at threshold';
        completionStop = evidence.reason;
      } else if (calibration &&
          (streamed.usage?.input == null || streamed.usage?.output == null)) {
        completionStop = 'calibration usage unavailable';
      }
    }
    await seams.beforeStepCommit?.call(turn);
    final committed = await _mergeStep(turn, exchange, {
      'state': 'completed',
      'stop': streamed.stop!.wire,
      'capability': evidence.toJson(),
      'nativeStop': ?completionStop,
      'attempts': attempts,
      if (streamed.usage case final usage?) 'usage': _usageJson(usage),
      'context': context,
      'output': [for (final part in parts) ?_outputEntry(part)],
    });
    if (!committed) return _End('cancelled', _cancelReason);
    await seams.afterStepCommit?.call(turn);
    if (!_ownsCurrentStep(turn, exchange, state: 'completed')) {
      return _End('cancelled', _cancelReason);
    }

    final calls = [
      for (final part in parts.whereType<_CallPart>())
        ToolCall(
          callId: part.callId,
          name: part.name,
          argumentsJson: part.arguments,
        ),
    ];
    if (calls.isEmpty) {
      if (completionStop != null && !token.isCancelled) {
        return _End('stopped', _nativeMessage(completionStop));
      }
      // An interrupt during the commit still cancels the exchange; the step
      // arrived whole and stays committed. Otherwise the exchange decides
      // whether a steer keeps it going.
      return token.isCancelled
          ? _End('cancelled', _cancelReason)
          : const _Answered();
    }

    // Every call is submitted before any is awaited, so the runtime's own
    // bounds decide what runs, queues or is refused busy.
    final errors = await Future.wait([
      for (final call in calls) _runCall(call, token, stepTurn: turn),
    ]);
    for (final error in errors) {
      if (error is StorageError) throw error;
    }
    final broken = errors.nonNulls.firstOrNull;
    if (broken != null) return _End('failed', 'tool runtime error: $broken');
    if (completionStop != null) {
      return _End('stopped', _nativeMessage(completionStop));
    }
    return const _Continue();
  }

  /// Settles a build that threw: cancellation first, then today's durable
  /// failure on a step record without steers (design D12).
  Future<_End> _buildFailed(
    int turn,
    String exchange,
    CancelToken token,
    JournalRecord record,
    bool steered,
    String message,
  ) async {
    if (token.isCancelled) {
      return steered
          ? _End('cancelled', _cancelReason)
          : _cancelStep(turn, exchange);
    }
    if (steered && !await _applyForExchange(exchange, record)) {
      return _End('cancelled', _cancelReason);
    }
    await _mergeStep(turn, exchange, {'state': 'failed', 'reason': message});
    return _End('stopped', message);
  }

  Future<Object?> _runCall(
    ToolCall call,
    CancelToken token, {
    required int stepTurn,
  }) async {
    try {
      await runtime.run(
        call,
        cancel: token,
        stepTurn: stepTurn,
        selection: _active,
      );
      return null;
    } on Object catch (e) {
      return e;
    }
  }

  Future<_Streamed> _stream(
    ModelRequest request,
    int turn,
    CancelToken token,
  ) async {
    final streamed = _Streamed();
    try {
      await for (final event in provider.stream(request, cancel: token)) {
        switch (event) {
          case TextDelta(:final text):
            streamed.addText(event);
            _deltas.add(StreamDelta(turn, 'text', text));
          case TextDeltaPosition(:final delta, :final outputIndex):
            streamed.positionText(delta, outputIndex);
          case ReasoningSummaryDelta(:final text):
            _deltas.add(StreamDelta(turn, 'reasoning', text));
          case OpaqueItem(:final json, :final outputIndex):
            streamed.add(_ReasoningPart(json, outputIndex));
          case CompactionItem(:final json, :final outputIndex):
            streamed.add(_CompactionPart(json, outputIndex));
          case ToolCall(
            :final callId,
            :final name,
            :final argumentsJson,
            :final outputIndex,
          ):
            streamed.add(_CallPart(callId, name, argumentsJson, outputIndex));
          case Usage():
            streamed.usage = event;
          case Completed(:final stop):
            streamed.stop = stop;
          case Failed(:final failure):
            streamed.failure = failure;
        }
      }
    } on Object catch (e) {
      streamed.failure ??= ProviderFailure(
        kind: ProviderFailureKind.modelRequest,
        message: 'the model stream failed: $e',
      );
    }
    if (streamed.stop == null && streamed.failure == null) {
      streamed.failure = ProviderFailure(
        kind: ProviderFailureKind.protocol,
        message: 'the model stream ended without a result',
      );
    }
    return streamed;
  }

  /// Waits [delay], or until [token] is cancelled.
  Future<void> _wait(Duration delay, CancelToken token) {
    final custom = seams.sleep;
    if (custom != null) {
      return Future.any<void>([custom(delay), token.whenCancelled]);
    }
    final done = Completer<void>();
    final timer = Timer(delay, done.complete);
    final detach = token.listen(() {
      timer.cancel();
      if (!done.isCompleted) done.complete();
    });
    return done.future.whenComplete(detach);
  }

  String _failureReason(ProviderFailure failure, int attempts) {
    final base = attempts > 1
        ? 'model request failed after $attempts attempts: ${failure.message}'
        : 'model request failed: ${failure.message}';
    final asked = failure.retryAfter;
    return asked != null && asked > maxRetryAfter
        ? '$base; the server asked to wait ${asked.inSeconds} s'
        : base;
  }

  String _overflowMessage(int? used) {
    final window = contextWindow;
    final size = used == null
        ? 'unknown tokens in use'
        : window == null
        ? '~${formatTokens(used)} tokens in use'
        : '~${formatTokens(used)} of ${formatTokens(window)} tokens';
    return 'context overflow: $size; rewind or start a new session';
  }

  bool _ownsStep(
    GuardedRead read,
    int turn,
    String exchange, {
    String state = 'running',
  }) {
    final step = read(_stepPath(turn));
    final owner = read('body/exchanges/$exchange');
    return step is Map<String, Object?> &&
        step['exchange'] == exchange &&
        step['state'] == state &&
        owner is Map<String, Object?> &&
        owner['state'] == 'running';
  }

  bool _ownsCurrentStep(int turn, String exchange, {String state = 'running'}) {
    final tree = writer.tree;
    return _ownsStep(
      (path) => tree.get(SessionPath.parse(path)),
      turn,
      exchange,
      state: state,
    );
  }

  Future<_End> _cancelStep(int turn, String exchange) async {
    await _mergeStep(turn, exchange, {
      'state': 'cancelled',
      'reason': _cancelReason,
    });
    return _End('cancelled', _cancelReason);
  }

  Future<bool> _mergeStep(
    int turn,
    String exchange,
    Map<String, Object?> fields, {
    CancelToken? admitting,
    int? minimumVcsSequence,
  }) async {
    final outcome = await _gated(
      () => writer.applyGuarded((read) {
        if (!_ownsStep(read, turn, exchange) ||
            (admitting?.isCancelled ?? false)) {
          return const GuardedRefusal('stale');
        }
        return GuardedAppend(
          JournalRecord(
            turn: turn,
            path: _stepPath(turn),
            op: Op.merge,
            value: fields,
          ),
        );
      }, minimumVcsSequence: minimumVcsSequence),
    );
    return outcome is Applied;
  }

  Future<bool> _applyForExchange(String exchange, JournalRecord record) async {
    final outcome = await _gated(
      () => writer.applyGuarded((read) {
        final owner = read('body/exchanges/$exchange');
        if (owner is! Map<String, Object?> || owner['state'] != 'running') {
          return const GuardedRefusal('stale');
        }
        return GuardedAppend(record);
      }),
    );
    return outcome is Applied;
  }

  Future<CommittedUpdate> _apply(JournalRecord record) =>
      _gated(() => writer.apply(record));

  Future<T> _gated<T>(Future<T> Function() operation) =>
      runtime.writeGate.run(operation);
}

/// The prompt an exchange starts with and the `command` that produced it.
final class _Expanded {
  const _Expanded(this.text, [this.command]);

  final String text;
  final Map<String, Object?>? command;
}

/// A Kehai home that does not exist, for a runtime attached without one.
final Directory _noHome = Directory(
  p.join(Directory.systemTemp.path, 'kehai-no-home'),
);

const Map<String, Object?> _interrupted = {
  'state': 'cancelled',
  'reason': 'interrupted',
};

String _exchangeKey(int turn) => 'x-${turn.toString().padLeft(8, '0')}';

String _stepPath(int turn) => 'body/steps/s-${turn.toString().padLeft(8, '0')}';

Map<String, Object?> _usageJson(Usage usage) => {
  'input': ?usage.input,
  'cachedInput': ?usage.cachedInput,
  'output': ?usage.output,
  'reasoning': ?usage.reasoning,
};

Map<String, Object?>? _outputEntry(_Part part) => switch (part) {
  _TextPart(:final text) when text.isEmpty => null,
  _TextPart(:final text) => {'type': 'text', 'text': '$text'},
  _CompactionPart(:final json) => {'type': 'compaction', 'item': json},
  _ReasoningPart(:final json) => {'type': 'reasoning', 'item': json},
  _CallPart(:final callId, :final name, :final arguments) => {
    'type': 'call',
    'call': callKey(callId),
    'callId': callId,
    'name': name,
    'arguments': arguments,
  },
};

/// What a step led to.
sealed class _StepOutcome {
  const _StepOutcome();
}

/// The exchange ends with this step.
final class _End extends _StepOutcome {
  const _End(this.state, this.reason, {this.drop, this.stale = false});

  final String state;
  final String? reason;

  /// The reason queued steers are dropped with, when not the state.
  final String? drop;

  /// The attachment found the exchange stopped: no end record is written.
  final bool stale;
}

/// The step's calls are all terminal and the exchange goes on.
final class _Continue extends _StepOutcome {
  const _Continue();
}

/// The step answered with no calls and no stop; queued steers decide.
final class _Answered extends _StepOutcome {
  const _Answered();
}

/// A steered candidate failed [guard]; no step was created.
final class _Rejected extends _StepOutcome {
  const _Rejected(this.members, this.guard);

  final List<SteerEntry> members;
  final String guard;
}

/// One part of a streamed response, in arrival order.
sealed class _Part {
  _Part(this.index);

  /// The backend's output index, or null when it sent none.
  int? index;

  /// The arrival sequence, set by [_Streamed.add].
  int seq = 0;
}

final class _TextPart extends _Part {
  _TextPart(super.index);

  final StringBuffer text = StringBuffer();
}

final class _CompactionPart extends _Part {
  _CompactionPart(this.json, super.index);
  final Map<String, Object?> json;
}

final class _ReasoningPart extends _Part {
  _ReasoningPart(this.json, super.index);

  final Map<String, Object?> json;
}

final class _CallPart extends _Part {
  _CallPart(this.callId, this.name, this.arguments, super.index);

  final String callId;
  final String name;
  final String arguments;
}

/// What one response streamed.
final class _Streamed {
  final List<_Part> _parts = [];
  final Map<TextDelta, _TextPart> _textParts = Map.identity();
  Usage? usage;
  StopReason? stop;
  ProviderFailure? failure;

  void add(_Part part) {
    part.seq = _parts.length;
    _parts.add(part);
  }

  void addText(TextDelta delta) {
    final part = _TextPart(delta.outputIndex)..text.write(delta.text);
    if (delta.outputIndex == null) _textParts[delta] = part;
    add(part);
  }

  void positionText(TextDelta delta, int index) {
    _textParts[delta]?.index = index;
  }

  /// The parts by output index, then the unindexed ones in arrival order.
  List<_Part> ordered() {
    // Coalesce only after position updates, so anonymous deltas for distinct
    // done messages cannot accidentally share an output position.
    final grouped = <_Part>[];
    for (final part in _parts) {
      if (part is! _TextPart) {
        grouped.add(part);
        continue;
      }
      _TextPart? target;
      if (part.index != null) {
        target = grouped
            .whereType<_TextPart>()
            .where((text) => text.index == part.index)
            .lastOrNull;
      } else if (grouped.lastOrNull case _TextPart(index: null) && final last) {
        target = last;
      }
      if (target == null) {
        target = _TextPart(part.index)..seq = part.seq;
        grouped.add(target);
      }
      target.text.write(part.text);
    }
    final indexed = grouped.where((part) => part.index != null).toList()
      ..sort((a, b) {
        final byIndex = a.index!.compareTo(b.index!);
        return byIndex != 0 ? byIndex : a.seq.compareTo(b.seq);
      });
    return [...indexed, ...grouped.where((part) => part.index == null)];
  }
}

bool _fieldRejected(ProviderFailure failure) =>
    (failure.kind == ProviderFailureKind.invalidRequest ||
        failure.kind == ProviderFailureKind.notPermitted) &&
    (failure.param == 'context_management' ||
        ('${failure.code ?? ''} ${failure.message}').toLowerCase().contains(
          'context_management',
        ));

String _nativeMessage(String reason) =>
    'native compaction stopped: $reason; '
    'explicitly select off or a different policy, rewind, or start a new session';
