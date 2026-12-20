import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:kehai/kehai.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart' show addTearDown;

import 'fake_provider.dart';
import 'loop_support.dart';
import 'rpc_support.dart';
import 'selection_support.dart';
import 'session_support.dart';

export 'selection_support.dart'
    show toolUse, endTurn, callOf, textOnly, HookTool;

/// A provider answering request `n` with `scripts[n]`, where any request can
/// be held before its first event.
final class HeldProvider implements ModelProvider {
  /// Creates the provider; [estimate] sizes every request when given.
  HeldProvider(this.scripts, {this.id = 'fake', int? estimate})
    : fake = FakeProvider(
        (request, cancel, call) => const Stream.empty(),
        estimator: estimate == null ? null : (_) => estimate,
      );

  /// The scripted responses, in request order.
  final List<List<ProviderEvent>> scripts;

  /// Sizes requests; also records them.
  final FakeProvider fake;

  @override
  final String id;

  final Map<int, Completer<void>> _holds = {};
  final Map<int, Completer<void>> _reached = {};

  /// Every request received, in order.
  List<ModelRequest> get requests => fake.requests;

  /// Holds request [call] (0-based) before its first event until [release].
  void hold(int call) => _holds[call] = Completer<void>();

  /// Releases held request [call].
  void release(int call) => _holds[call]!.complete();

  /// Completes when request [call] has been sent.
  Future<void> reached(int call) =>
      (_reached[call] ??= Completer<void>()).future;

  /// The user message texts of request [call], in order.
  List<String> userTexts(int call) => [
    for (final item in requests[call].items)
      if (item case UserMessage(:final text)) text,
  ];

  @override
  Stream<ProviderEvent> stream(ModelRequest request, {CancelToken? cancel}) {
    fake.requests.add(request);
    final call = fake.requests.length - 1;
    (_reached[call] ??= Completer<void>()).complete();
    return _events(call, cancel);
  }

  Stream<ProviderEvent> _events(int call, CancelToken? cancel) async* {
    final hold = _holds[call];
    if (hold != null) {
      await Future.any<void>([
        hold.future,
        if (cancel != null) cancel.whenCancelled,
      ]);
    }
    if (cancel?.isCancelled ?? false) {
      yield Failed(
        ProviderFailure(
          kind: ProviderFailureKind.cancelled,
          message: 'cancelled',
        ),
      );
      return;
    }
    yield* Stream.fromIterable(scripts[call]);
  }

  /// When set, sizes requests in place of the default estimate; it may
  /// throw, as a failing estimate inside a build does.
  int Function(ModelRequest request)? estimator;

  @override
  TokenEstimate estimate(ModelRequest request) {
    final custom = estimator;
    return custom == null
        ? fake.estimate(request)
        : TokenEstimate(custom(request));
  }

  @override
  Future<List<ModelInfo>> listModels() async => const [];
}

/// A driver, runtime and hooked writer for steering tests.
final class SteerRig {
  SteerRig._(this.writer, this.io, this.runtime, this.provider, this.driver);

  final SessionWriter writer;
  final HookedIo io;
  final ToolRuntime runtime;
  final HeldProvider provider;
  final ExchangeDriver driver;

  /// Every retry wait the driver asked for; none of them passes real time.
  final List<Duration> waits = [];

  /// Runs after each build's snapshot is captured, before perception is
  /// collected; null runs nothing.
  Future<void> Function()? onCaptured;

  /// Runs right after a steered step's attachment entered the write gate.
  void Function(int turn)? onAttachQueued;

  /// Runs before each step's completion record.
  Future<void> Function(int turn)? beforeStepCommit;

  /// The journal flush holds and write failures of this rig's writer.
  late final JournalHolds holds = JournalHolds(io);

  /// The exchange admitted by the last [start].
  late SubmitAdmitted admitted;

  /// The id of the last [start].
  late String request;

  /// Creates the rig. [tools] are registered by name, such as `read`. With
  /// [reopen], the session under [root] is opened instead of created.
  static Future<SteerRig> create(
    List<List<ProviderEvent>> scripts, {
    Map<String, Tool> tools = const {},
    UserConfig config = const UserConfig(),
    String providerId = 'fake',
    String model = 'm1',
    int? estimate,
    int? contextWindow,
    Directory? root,
    bool reopen = false,
  }) async {
    final dir = root ?? await tempDir();
    final ws = Directory(p.join(dir.path, 'ws'))..createSync(recursive: true);
    Directory(p.join(ws.path, '.git')).createSync(recursive: true);
    final SessionWriter writer;
    late HookedIo io;
    if (reopen) {
      writer = await SessionWriter.open(
        // The session's own folder sits in the sessions folder `s`.
        Directory(p.join(dir.path, 's'))
            .listSync()
            .whereType<Directory>()
            .single,
        decorate: (inner) => io = HookedIo(inner),
      );
    } else {
      (writer, io) = await createHooked(Directory(p.join(dir.path, 's')));
    }
    final home = Directory(p.join(dir.path, 'home'))
      ..createSync(recursive: true);
    final runtime = await ToolRuntime.attach(
      writer,
      ResultStore(writer.sessionDir),
      workspace: ws,
      tools: tools,
      gate: const AllowAllStage(),
      kehaiHome: home,
      model: model,
      config: config,
    );
    final provider = HeldProvider(scripts, id: providerId, estimate: estimate);
    late final SteerRig rig;
    final driver = ExchangeDriver(
      writer: writer,
      runtime: runtime,
      provider: provider,
      model: model,
      contextWindow: contextWindow,
      onRequestCaptured: () async => rig.onCaptured?.call(),
      seams: DriverSeams(
        attachQueued: (turn) => rig.onAttachQueued?.call(turn),
        beforeStepCommit: (turn) async => rig.beforeStepCommit?.call(turn),
        sleep: (delay) async => rig.waits.add(delay),
      ),
    );
    return rig = SteerRig._(writer, io, runtime, provider, driver);
  }

  /// Submits [text] as request [id] and keeps its admission.
  Future<SubmitAdmitted> start(String id, String text) async {
    final outcome = await driver.submit(
      id: id,
      text: text,
      turn: writer.currentTurn,
    );
    request = id;
    return admitted = outcome as SubmitAdmitted;
  }

  /// Steers the last started exchange, or [exchange] of [request].
  Future<SteerOutcome> steer(
    String id,
    String text, {
    String? exchange,
    String? request,
  }) => driver.steer(
    id: id,
    text: text,
    exchange: exchange ?? admitted.exchange,
    request: request ?? this.request,
  );

  /// The recorded node of request [id], or null.
  Map<String, Object?>? req(String id) =>
      writer.tree.get(SessionPath.parse('meta/requests/$id'))
          as Map<String, Object?>?;

  /// The step node at journal [turn], or null.
  Map<String, Object?>? stepAt(int turn) =>
      writer.tree.get(SessionPath.parse('body/steps/s-${pad8(turn)}'))
          as Map<String, Object?>?;

  /// Every step node, in key order.
  List<MapEntry<String, Map<String, Object?>>> get steps {
    final node = writer.tree.get(SessionPath.parse('body/steps'));
    if (node is! Map<String, Object?>) return const [];
    return [
      for (final key in node.keys.toList()..sort())
        MapEntry(key, node[key]! as Map<String, Object?>),
    ];
  }

  /// The texts the steps list as steers, in step order.
  List<List<String>> get steeredTexts => [
    for (final step in steps)
      if (step.value['steers'] case final List<Object?> list)
        [for (final s in list) (s! as Map<String, Object?>)['text']! as String],
  ];

  /// The exchange node of the last [start].
  Map<String, Object?> get exchange =>
      writer.tree.get(SessionPath.parse('body/exchanges/${admitted.exchange}'))!
          as Map<String, Object?>;

  /// Closes the driver, the runtime and the writer.
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await runtime.close();
    await driver.close();
    await writer.close();
  }

  bool _closed = false;

  /// The directory holding this rig's workspace, home and sessions folder.
  Directory get root => writer.sessionDir.parent.parent;
}

/// The JSON records of the journal of [writer], in order.
List<Map<String, Object?>> journalRecords(SessionWriter writer) => [
  for (final line in File(
    journalOf(writer.sessionDir).path,
  ).readAsLinesSync().where((l) => l.trim().isNotEmpty))
    jsonDecode(line) as Map<String, Object?>,
];

/// A tool whose run waits on [gate] and records when it started.
final class GatedTool implements Tool {
  /// Creates the tool.
  GatedTool();

  /// Completes when a run started.
  final Completer<void> started = Completer<void>();

  /// Releases the run.
  final Completer<void> gate = Completer<void>();

  /// Completes when a run returned.
  final Completer<void> finished = Completer<void>();

  @override
  Future<ToolOutcome> run(
    ToolContext context,
    Map<String, Object?> input,
  ) async {
    if (!started.isCompleted) started.complete();
    await gate.future;
    if (!finished.isCompleted) finished.complete();
    return const ToolOutcome(summary: 'ok');
  }
}

/// A tool whose run `n` (from 0) waits until [release] is called for it.
final class RunGates implements Tool {
  final Map<int, Completer<void>> _started = {};
  final Map<int, Completer<void>> _gates = {};
  int _runs = 0;

  Completer<void> _of(Map<int, Completer<void>> map, int n) =>
      map.putIfAbsent(n, Completer<void>.new);

  /// Completes when run [n] started.
  Future<void> started(int n) => _of(_started, n).future;

  /// Lets run [n] return.
  void release(int n) {
    final gate = _of(_gates, n);
    if (!gate.isCompleted) gate.complete();
  }

  @override
  Future<ToolOutcome> run(
    ToolContext context,
    Map<String, Object?> input,
  ) async {
    final n = _runs++;
    _of(_started, n).complete();
    await _of(_gates, n).future;
    return const ToolOutcome(summary: 'ok');
  }
}

/// A `read` call with id [id], for a [HookTool] or [GatedTool] under `read`.
ToolCall readCall(String id) => callOf(id, 'read', '{"path":"a.txt"}');

/// A step answering with call [id] and stopping for tool use.
List<ProviderEvent> callStep(String id) => [readCall(id), toolUse];

/// Merges [steers] (`{request, text}` pairs) into step [turn].
Future<void> listSteers(
  SessionWriter w,
  int turn,
  List<(String, String)> steers,
) => w.apply(
  JournalRecord(
    turn: turn,
    path: 'body/steps/s-${pad8(turn)}',
    op: Op.merge,
    value: {
      'steers': [
        for (final (request, text) in steers)
          {'request': request, 'text': text},
      ],
    },
  ),
);

/// The items of [request] as short strings: `user:<text>`,
/// `assistant:<text>`, `call:<id>`, `output:<id>`, `compaction:<id>`,
/// `reasoning:<id>`; the sensorium item last is `sensorium`.
List<String> describe(ModelRequest request) {
  final items = request.items;
  return [
    for (var i = 0; i < items.length; i++)
      if (i == items.length - 1)
        'sensorium'
      else
        switch (items[i]) {
          UserMessage(:final text) => 'user:$text',
          AssistantMessage(:final text) => 'assistant:$text',
          ToolCallItem(:final callId) => 'call:$callId',
          ToolOutputItem(:final callId) => 'output:$callId',
          OpaqueCompactionItem(:final json) => 'compaction:${json['id']}',
          OpaqueReasoningItem(:final json) => 'reasoning:${json['id']}',
        },
  ];
}

/// An opaque compaction item [id] as the provider sends it.
Map<String, Object?> compactionItem(String id) => {
  'type': 'compaction',
  'id': id,
  'encrypted_content': 'cipher-$id',
};

/// A `read` call [id] at output [index].
ToolCall readAt(String id, int index) => ToolCall(
  callId: id,
  name: 'read',
  argumentsJson: '{"path":"a.txt"}',
  outputIndex: index,
);

/// Holds journal flushes of [io] whose last written line matches a test.
final class JournalHolds {
  /// Installs the holds on [io].
  JournalHolds(HookedIo io) {
    io.onWrite = (bytes) async {
      _last = utf8.decode(bytes, allowMalformed: true);
      final fail = failWhen;
      if (fail != null && fail(_last)) {
        throw const FileSystemException('injected write failure');
      }
    };
    io.beforeFlush = () async {
      final failFlush = failFlushWhen;
      if (failFlush != null && failFlush(_last)) {
        throw const FileSystemException('injected flush failure');
      }
      for (final hold in _holds) {
        if (!hold._reached.isCompleted && hold._when(_last)) {
          hold._reached.complete();
          await hold._release.future;
        }
      }
    };
  }

  String _last = '';
  final List<JournalHold> _holds = [];

  /// When set, a write whose bytes match fails before reaching the disk.
  bool Function(String line)? failWhen;

  /// When set, the flush after a written line that matches fails; the line
  /// itself reached the file.
  bool Function(String line)? failFlushWhen;

  /// Holds the first flush after a line matching [when] was written.
  JournalHold holdWhen(bool Function(String line) when) {
    final hold = JournalHold._(when);
    _holds.add(hold);
    return hold;
  }
}

/// One held journal flush.
final class JournalHold {
  JournalHold._(this._when);

  final bool Function(String line) _when;
  final Completer<void> _reached = Completer<void>();
  final Completer<void> _release = Completer<void>();

  /// Completes when the flush is held.
  Future<void> get reached => _reached.future;

  /// Lets the flush through.
  void release() {
    if (!_release.isCompleted) _release.complete();
  }
}

/// Holds every permit of [gate] until released.
final class GateHolders {
  /// Takes all [permits] of [gate].
  GateHolders(WriteGate gate, {int permits = writeGatePermits}) {
    for (var i = 0; i < permits; i++) {
      final release = Completer<void>();
      _releases.add(release);
      gate.run(() => release.future).ignore();
    }
  }

  final List<Completer<void>> _releases = [];

  /// Releases one permit.
  void releaseOne() => _releases.removeAt(0).complete();

  /// Releases every permit still held.
  void releaseAll() {
    for (final r in _releases) {
      r.complete();
    }
    _releases.clear();
  }
}

/// Copies the directory [from] into [to], recursively.
void copyTree(Directory from, Directory to) {
  to.createSync(recursive: true);
  for (final entity in from.listSync()) {
    final target = p.join(to.path, p.basename(entity.path));
    if (entity is Directory) {
      copyTree(entity, Directory(target));
    } else if (entity is File) {
      entity.copySync(target);
    }
  }
}

/// Settings selecting provider-native compaction for provider `openai`, or
/// with [off] no compaction; [window] sets the ChatGPT-account context window
/// of `gpt-5.5`.
UserConfig nativeSettings({
  int threshold = 100000,
  bool off = false,
  int? window,
}) => UserConfig(
  providers: {
    'openai': ProviderConfig(
      compaction: CompactionSettings(
        strategy: off
            ? CompactionStrategy.off
            : CompactionStrategy.providerNative,
        threshold: threshold,
      ),
      routes: {
        if (window != null)
          'chatgpt-account': RouteConfig(
            models: {'gpt-5.5': RouteModelConfig(contextWindow: window)},
          ),
      },
    ),
  },
);

/// The details of a steer admission for [exchange].
Map<String, Object?> steerDetails(
  String exchange, {
  String request = 'r1',
  String text = 'steer',
  int order = 1,
}) => {
  'kind': 'steer',
  'exchange': exchange,
  'request': request,
  'text': text,
  'order': order,
};

/// The request record of [id] in [w], or null when it has none.
Map<String, Object?>? requestOf(SessionWriter w, String id) =>
    w.tree.get(SessionPath.parse('meta/requests/$id')) as Map<String, Object?>?;

/// Sends a submit [id] over [rig] at the writer's current turn.
void submitOver(RpcRig rig, String id, [String text = 'go']) => rig.send({
  'type': 'submit',
  'id': id,
  'text': text,
  'turn': rig.writer.currentTurn,
});

/// Sends steer [id] with [text] over [rig] for [exchange] of [request].
void steerOver(
  RpcRig rig,
  String id,
  String text, {
  required String exchange,
  String request = 'r1',
}) => rig.send({
  'type': 'steer',
  'id': id,
  'text': text,
  'exchange': exchange,
  'request': request,
});

/// The key of the exchange that submit [request] opened in [w].
String exchangeOf(SessionWriter w, String request) {
  final exchanges =
      w.tree.get(SessionPath.parse('body/exchanges'))! as Map<String, Object?>;
  return exchanges.entries
      .singleWhere(
        (e) => e.value is Map && (e.value! as Map)['request'] == request,
      )
      .key;
}

/// Records [id] as a steer dropped as stale, through [w].
Future<void> seedDroppedSteer(SessionWriter w, String id) => w.admit(
  id,
  'fp-$id',
  details: steerDetails('x-00000099'),
  drop: () => droppedReason('stale exchange'),
);

/// The line [w] would write for a steer admission of [id]: the journal line
/// that records it `admitted`.
bool admissionOf(String line, String id) =>
    line.contains('"meta/requests/$id"') && line.contains('"admitted"');

/// Reopens the session of [rig] as a new engine run would: a new rig on the
/// same folder, with every unfinished exchange finalized.
Future<SteerRig> resumeRig(
  SteerRig rig, [
  List<List<ProviderEvent>> scripts = const [],
]) async {
  await rig.close();
  final next = await SteerRig.create(scripts, root: rig.root, reopen: true);
  addTearDown(next.close);
  await next.driver.finalizeUnfinished();
  return next;
}

/// Whether [request] carries a user message with exactly [text].
bool carries(ModelRequest request, String text) =>
    request.items.any((item) => item is UserMessage && item.text == text);

/// The call record of [callId] in [w].
Map<String, Object?> callRecord(SessionWriter w, String callId) =>
    (w.tree.get(SessionPath.parse('body/calls'))! as Map<String, Object?>)
            .values
            .singleWhere((c) => c is Map && c['callId'] == callId)
        as Map<String, Object?>;

/// Whether the call record of [callId] in [w] reached a terminal status.
bool callSettled(SessionWriter w, String callId) =>
    !const {'pending', 'running'}.contains(callRecord(w, callId)['status']);
