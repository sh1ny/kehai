/// The RPC server over the exchange driver (design D11).
library;

import 'dart:async';
import 'dart:io';

import '../config/effort.dart';
import '../loop/driver.dart';
import '../loop/selection.dart';
import '../loop/steering.dart';
import '../results/descriptor.dart';
import '../results/handles.dart';
import '../results/line_pages.dart';
import '../session/errors.dart';
import '../session/path.dart';
import '../session/record.dart';
import '../session/writer.dart';
import '../session/tree.dart';
import '../tools/ask.dart';
import '../tools/runtime.dart';
import 'codec.dart';
import 'protocol.dart';
import 'pump.dart';

/// The facts `hello` reports.
final class HelloInfo {
  /// Creates the facts.
  const HelloInfo({
    required this.session,
    required this.workspace,
    required this.model,
    this.requests = 0,
    this.calls = 0,
    this.jobs = 0,
    this.exchanges = 0,
  });

  /// The session id.
  final String session;

  /// The canonical workspace path.
  final String workspace;

  /// The model slug.
  final String model;

  /// Requests recorded `interrupted` when the session opened.
  final int requests;

  /// Call nodes finalized when the session opened.
  final int calls;

  /// Job nodes finalized when the session opened.
  final int jobs;

  /// Exchanges finalized when the session opened.
  final int exchanges;
}

/// The [Answerer] that forwards prompts and withdrawals to the client.
///
/// The runtime is built with it before the server exists; the server binds it
/// to its output when it starts.
final class RpcAnswerer implements Answerer, ProgressSink {
  void Function(Map<String, Object?> event)? _emit;
  void Function(String kind, String delta)? _progress;

  /// Sends later prompts and withdrawals to [emit], and progress to
  /// [progress].
  void bind(
    void Function(Map<String, Object?> event) emit, {
    void Function(String kind, String delta)? progress,
  }) {
    _emit = emit;
    _progress = progress;
  }

  @override
  void prompt(PromptItem item) =>
      _emit?.call({'type': 'prompt', 'item': item.toJson()});

  @override
  void withdraw(String key) => _emit?.call({'type': 'withdraw', 'key': key});

  @override
  void progress(String kind, String delta) => _progress?.call(kind, delta);
}

/// How long the server waits for a cancelled exchange to end at shutdown.
const Duration _shutdownWait = Duration(seconds: 10);

/// The most `result` reads that run at once (design D13).
const int maxResultReads = 4;

/// How long one `result` read may take on the injected clock (design D13).
const Duration resultReadDeadline = Duration(seconds: 10);

/// Starts a timer; the server's clock for read deadlines, injectable.
typedef StartTimer = Timer Function(Duration duration, void Function() fire);

/// Opens a stored result's bytes for a `result` read, injectable.
typedef OpenResult = Future<ResultChunks> Function(File file);

/// Interrupts the running exchange; returns whether one was running.
typedef InterruptExchange = Future<bool> Function();

/// One running `result` read, from admission until its task stops.
final class _Read {
  _Read(this.id);

  final String id;
  late final Timer deadline;

  /// Set once its one reply or error was sent, or it timed out.
  bool settled = false;

  /// Set when it should stop at its next chunk: a timeout or shutdown.
  bool stopped = false;
}

/// Serves one client over [input] and [output].
///
/// The server reads commands only after it sent `hello` and the first
/// `snapshot`, so a caller finalizes a resumed session first.
final class RpcServer {
  /// Creates a server.
  RpcServer({
    required this.writer,
    required this.runtime,
    required this.driver,
    required this.answerer,
    required this.input,
    required this.output,
    required this.hello,
    this.limits = const PumpLimits(),
    this.startTimer = Timer.new,
    this.openResult = openResultChunks,
    this.interruptExchange,
  });

  /// The session writer.
  final SessionWriter writer;

  /// The tool runtime of the session.
  final ToolRuntime runtime;

  /// The exchange driver.
  final ExchangeDriver driver;

  /// The answerer the runtime was built with.
  final RpcAnswerer answerer;

  /// The client's commands.
  final Stream<List<int>> input;

  /// The client's events.
  final IOSink output;

  /// What `hello` reports.
  final HelloInfo hello;

  /// The output bounds.
  final PumpLimits limits;

  /// The clock of `result` read deadlines.
  final StartTimer startTimer;

  /// Opens a stored result for a `result` read.
  final OpenResult openResult;

  /// Interrupts the running exchange in place of the driver, for tests.
  final InterruptExchange? interruptExchange;

  /// Whether the output channel failed; the engine then exits 1.
  bool get outputFailed => _pump.broken;

  /// The reliable bytes waiting to be written.
  int get pendingReliableBytes => _pump.reliableBytes;

  /// The droppable output bytes queued or being written.
  int get pendingDroppableBytes => _pump.droppableBytes;

  /// Whether a resync is waiting to be written.
  bool get resyncPending => _pump.resyncPending;

  late final OutputPump _pump = OutputPump(
    output,
    limits: limits,
    resync: _resyncEvents,
    onRelief: _syncReading,
    onSaturated: _syncReading,
    onFailure: _outputFailure,
  );
  final Map<String, _Read> _reads = {};
  final Completer<int> _end = Completer<int>();
  StreamSubscription<CommittedUpdate>? _updates;
  StreamSubscription<LineEvent>? _commands;
  Future<void> _running = Future.value();
  bool _handling = false;
  bool _readPaused = false;

  /// Serves until the input ends or a fatal error; returns the exit code.
  ///
  /// On end of input the running exchange and every live call are cancelled
  /// (the calls with reason `shutdown`) and awaited, and the pump is flushed.
  /// Closing the runtime, the driver and the writer is the caller's, who owns
  /// them. After a `fatal` line the code is 1.
  Future<int> run() async {
    answerer.bind(
      _pump.send,
      progress: (kind, delta) => _pump.send(
        streamEvent(writer.currentTurn, kind, delta),
        droppable: true,
      ),
    );
    _pump.send(
      helloEvent(
        session: hello.session,
        workspace: hello.workspace,
        model: hello.model,
        requests: hello.requests,
        calls: hello.calls,
        jobs: hello.jobs,
        exchanges: hello.exchanges,
        effort: driver.selection.effort,
        selection: driver.selection.selection,
        models: [for (final info in driver.models) info.id],
        efforts: effortValues,
        sensoriumMaxTokens: runtime.config.sensorium.maxTokens,
      ),
    );
    final deltas = driver.deltas.listen(
      (d) => _pump.send(streamEvent(d.turn, d.kind, d.delta), droppable: true),
    );
    _subscribe();
    _sendSnapshot();

    final commands = _commands = readLines(input).listen(null);
    commands
      ..onData((event) {
        // After a failed output or once shutdown began, no command is
        // admitted, even one already buffered.
        if (_end.isCompleted || _pump.broken) return;
        _handling = true;
        _syncReading();
        _handle(event).whenComplete(() {
          _handling = false;
          _syncReading();
        });
      })
      ..onError((Object _) => _finish(0))
      ..onDone(() => _finish(0));
    final code = await _end.future;

    // Reads are cancelled and detached: their replies are dropped and no
    // file call is awaited, so a stalled one ends with the process.
    for (final read in _reads.values) {
      read
        ..stopped = true
        ..deadline.cancel();
    }
    await commands.cancel();
    await deltas.cancel();
    await _updates?.cancel();
    // The reasons are set before the exchange token cancels, which would
    // otherwise record its calls as cancelled by the user.
    final calls = runtime.cancelForShutdown();
    driver.cancelForShutdown();
    await calls;
    await _running.timeout(_shutdownWait, onTimeout: () {});
    answerer.bind((_) {});
    await _pump.flush();
    // An output failure before shutdown completes overrides a clean end.
    return _pump.broken ? 1 : code;
  }

  /// Reads commands only while none is being handled and the replies are not
  /// backed up past the reliable limit, so a stalled client's writes block.
  void _syncReading() {
    final commands = _commands;
    if (commands == null || _end.isCompleted) return;
    final wantPaused = _handling || _pump.saturated || _pump.broken;
    if (wantPaused == _readPaused) return;
    _readPaused = wantPaused;
    if (wantPaused) {
      commands.pause();
    } else {
      commands.resume();
    }
  }

  /// The output channel failed for good: reading stops and the engine shuts
  /// down without waiting for input EOF.
  void _outputFailure() {
    _syncReading();
    _finish(1);
  }

  void _finish(int code) {
    if (!_end.isCompleted) _end.complete(code);
  }

  void _fatal(String message) {
    if (_end.isCompleted) return;
    _pump.send(fatalEvent(message));
    _finish(1);
  }

  /// Subscribes to committed updates and takes the snapshot in one step, so no
  /// commit falls between them.
  void _subscribe() {
    _updates = writer.subscribe().listen(_onUpdate, onError: _onUpdateError);
  }

  void _sendSnapshot() => _pump.sendMaterialized(_snapshot);

  Future<Map<String, Object?>> _snapshot() async {
    // Capture authority before awaiting result projection. Updates committed
    // while it builds stay queued after this snapshot, in ordinary wire order.
    final offset = writer.committedLength;
    final turn = writer.currentTurn;
    final tree = writer.tree.toJson();
    final counter = driver.selection.selection;
    final status = await driver.compactionStatus(
      SessionTree.fromJson(tree),
      turn,
      chosen: driver.selection.snapshot,
    );
    return {
      ...snapshotEvent(
        offset: offset,
        turn: turn,
        tree: tree,
        selection: counter,
      ),
      'compaction': status,
    };
  }

  /// The events the pump writes for a pending resync: the client drops its
  /// mirror and starts again from this snapshot.
  ///
  /// The updates are resubscribed before the tree is read, in one step, so
  /// none falls between them; those committed since the resync was requested
  /// are in the snapshot and were not queued.
  Future<List<Map<String, Object?>>> _resyncEvents() async {
    unawaited(_updates?.cancel());
    if (!_end.isCompleted) _subscribe();
    final snapshot = await _snapshot();
    return [
      const {'type': 'resync'},
      snapshot,
    ];
  }

  void _onUpdate(CommittedUpdate update) {
    final record = update.record;
    _pump.send(
      updateEvent(update.offset, {
        'turn': record.turn,
        'path': record.path,
        'op': record.op.wire,
        'value': record.value,
      }),
      droppable: true,
    );
    final value = record.value;
    if (record.path.startsWith('body/exchanges/') &&
        value is Map<String, Object?> &&
        const {
          'done',
          'stopped',
          'failed',
          'cancelled',
        }.contains(value['state'])) {
      // The selection, the offset, the turn and the tree are captured
      // together when the pump materializes the status (design D11).
      _pump.sendMaterialized(() async {
        final offset = writer.committedLength;
        final turn = writer.currentTurn;
        final tree = SessionTree.fromJson(writer.tree.toJson());
        final counter = driver.selection.selection;
        final chosen = driver.selection.snapshot;
        return {
          'type': 'compaction_status',
          'offset': offset,
          'turn': turn,
          'selection': counter,
          'compaction': await driver.compactionStatus(
            tree,
            turn,
            chosen: chosen,
          ),
        };
      }, droppable: true);
    }
    // A client mirror holds no timeline to fold a rewind into; the resync
    // follows the update, which stays queued.
    if (record.op == Op.rewind) _pump.requestResync(keepQueued: true);
  }

  void _onUpdateError(Object error) {
    if (error is ResyncRequired) _pump.requestResync();
  }

  Future<void> _handle(LineEvent event) async {
    try {
      switch (event) {
        case OverlongLine():
          _pump.send(errorEvent('line too long (limit 1 MiB)'));
        case MalformedLine():
          _pump.send(errorEvent('invalid UTF-8'));
        case InputLine(:final text):
          final Command command;
          try {
            command = parseCommand(text);
          } on ProtocolError catch (e) {
            _pump.send(errorEvent(e.message, to: e.to));
            return;
          }
          await _dispatch(command);
      }
    } on StorageError catch (e) {
      _fatal('storage failure: ${e.message}');
    } on SessionError catch (e) {
      _pump.send(errorEvent(e.message));
    } on Object catch (e) {
      _pump.send(errorEvent('internal error: ${e.runtimeType}'));
    }
  }

  Future<void> _dispatch(Command command) async {
    switch (command) {
      case SubmitCommand():
        await _submit(command);
      case SteerCommand():
        await _steer(command);
      case DismissCommand(:final id, :final request):
        _pump.send(
          await driver.dismiss(request)
              ? replyEvent(id)
              : errorEvent('not a dropped steer', to: id),
        );
      case InterruptCommand():
        unawaited(_interrupt());
      case AnswerCommand(:final key, :final text, :final prefix):
        final refusal = runtime.prompts.reply(key, text, prefix: prefix);
        _pump.send(
          refusal == null
              ? replyEvent('answer', {'key': key})
              : errorEvent(refusal, to: 'answer'),
        );
      case StatusCommand(:final id):
        _status(id);
      case SelectCommand(:final model, :final setEffort, :final effort):
        _select(model, setEffort, effort);
      case ResultCommand():
        _result(command);
    }
  }

  /// Admits a `result` read or refuses it at once; an admitted read runs as
  /// its own task and replies when done, so command reading goes on (design
  /// D13).
  ///
  /// The id is checked before the read capacity: a command type name, a read
  /// still running (a timed-out one until its task stops) or an admitted
  /// request not yet ended makes it `result id <id> in use`, addressed to
  /// `result`.
  void _result(ResultCommand command) {
    final id = command.id;
    if (commandTypes.contains(id) || _reads.containsKey(id) || _admitted(id)) {
      _pump.send(errorEvent('result id $id in use', to: 'result'));
      return;
    }
    if (command.from == 0 || command.lines < 1) {
      _pump.send(errorEvent('invalid range', to: id));
      return;
    }
    if (!_inTree(command.handle)) {
      _pump.send(errorEvent('unknown result handle', to: id));
      return;
    }
    if (_reads.length >= maxResultReads) {
      _pump.send(errorEvent('busy: too many result reads', to: id));
      return;
    }
    final read = _Read(id);
    _reads[id] = read;
    read.deadline = startTimer(resultReadDeadline, () {
      if (read.settled || read.stopped) return;
      read
        ..settled = true
        ..stopped = true;
      _pump.send(errorEvent('result read timed out', to: id));
    });
    // The slot is held until the task stops, a timed-out one included.
    unawaited(
      _read(read, command).whenComplete(() {
        read.deadline.cancel();
        if (identical(_reads[id], read)) _reads.remove(id);
      }),
    );
  }

  Future<void> _read(_Read read, ResultCommand command) async {
    ResultChunks? source;
    try {
      final stored = resolveHandle(
        writer.tree,
        writer.sessionDir,
        command.handle,
      );
      final total = stored.descriptor.lines;
      final start = resolveStart(command.from, total);
      final LinePage page;
      if (start > total) {
        page = LinePage(lines: const [], from: start, total: total);
      } else {
        source = await openResult(stored.file);
        page = await readLinePage(
          source,
          from: start,
          count: command.lines,
          total: total,
          stopped: () => read.stopped,
        );
      }
      if (read.settled || read.stopped) return;
      read.settled = true;
      _pump.send(
        replyEvent(read.id, {
          'from': page.from,
          'last': page.last,
          'total': page.total,
          'cut': page.cut,
          'lines': page.lines,
        }),
      );
    } on LineReadStopped {
      // Timed out or shut down: its one answer was already settled.
    } on Object catch (e) {
      if (read.settled || read.stopped) return;
      read.settled = true;
      _pump.send(
        errorEvent('result read failed: ${_readFailure(e)}', to: read.id),
      );
    } finally {
      try {
        await source?.close();
      } on Object {
        // The page is settled; a failed close changes nothing for it.
      }
    }
  }

  /// Whether [handle] is the `result.handle` of a call node in the tree.
  bool _inTree(String handle) {
    final calls = writer.tree.get(SessionPath.parse('body/calls'));
    if (calls is! Map<String, Object?>) return false;
    for (final call in calls.values) {
      if (call case {'result': {'handle': final String held}}
          when held == handle) {
        return true;
      }
    }
    return false;
  }

  /// Whether [id] names a request admitted and not yet ended.
  bool _admitted(String id) {
    final node = writer.tree.get(SessionPath.parse('meta/requests/$id'));
    return node is Map<String, Object?> && node['state'] == 'admitted';
  }

  /// Applies `select` at once; its reply carries the status of its own
  /// selection, computed in the pump's serialized order, and no separate
  /// status follows (design D11).
  void _select(String? model, bool setEffort, String? effort) {
    final outcome = driver.select(
      model: model,
      setEffort: setEffort,
      effort: effort,
    );
    switch (outcome) {
      case SelectRefused(:final message):
        _pump.send(errorEvent(message, to: 'select'));
      case SelectAccepted(:final snapshot, :final selection):
        _pump.sendMaterialized(() async {
          final offset = writer.committedLength;
          final turn = writer.currentTurn;
          final tree = SessionTree.fromJson(writer.tree.toJson());
          return replyEvent('select', {
            'model': snapshot.model,
            'effort': snapshot.effort,
            'selection': selection,
            'offset': offset,
            'turn': turn,
            'compaction': await driver.compactionStatus(
              tree,
              turn,
              chosen: snapshot,
            ),
          });
        });
    }
  }

  Future<void> _submit(SubmitCommand command) async {
    final id = command.id;
    final outcome = await driver.submit(
      id: id,
      text: command.text,
      turn: command.turn,
    );
    switch (outcome) {
      case SubmitAdmitted(:final exchange, :final done):
        _pump.send(replyEvent(id, {'state': 'admitted', 'exchange': exchange}));
        _running = done.then<void>((_) {}, onError: _exchangeFailed);
      case SubmitDuplicate(:final state, :final node):
        _pump.send(replyEvent(id, _recorded(state, node)));
      case SubmitCollision():
        _pump.send(errorEvent('request id collision', to: id));
      case SubmitStale(:final turn):
        _pump.send(errorEvent('stale: session is at turn $turn', to: id));
      case SubmitBusy():
        _pump.send(errorEvent('busy: an exchange is running', to: id));
      case SubmitRefused(:final message):
        _pump.send(errorEvent(message, to: id));
    }
  }

  /// Answers `steer`; every reply is addressed to its id, a writer that
  /// refused the admission included (design D12).
  Future<void> _steer(SteerCommand command) async {
    final id = command.id;
    final SteerOutcome outcome;
    try {
      outcome = await driver.steer(
        id: id,
        text: command.text,
        exchange: command.exchange,
        request: command.request,
      );
    } on StorageError {
      rethrow;
    } on SessionError catch (e) {
      _pump.send(errorEvent(e.message, to: id));
      return;
    }
    switch (outcome) {
      case SteerAdmitted():
        _pump.send(replyEvent(id, {'state': 'admitted'}));
      case SteerDropped(:final reason):
        _pump.send(replyEvent(id, {'state': 'failed', 'reason': reason}));
      case SteerDuplicate(:final state, :final node):
        _pump.send(replyEvent(id, _recorded(state, node)));
      case SteerCollision():
        _pump.send(errorEvent('request id collision', to: id));
      case SteerRefused(:final message):
        _pump.send(errorEvent(message, to: id));
    }
  }

  void _exchangeFailed(Object error) {
    if (error is StorageError) {
      _fatal('storage failure: ${error.message}');
    } else {
      _pump.send(errorEvent('exchange failed: ${error.runtimeType}'));
    }
  }

  Future<void> _interrupt() async {
    final bool running;
    try {
      running = await (interruptExchange ?? driver.interrupt)();
    } on StorageError catch (e) {
      _fatal('storage failure: ${e.message}');
      return;
    } on Object catch (e) {
      _pump.send(
        errorEvent('interrupt failed: ${e.runtimeType}', to: 'interrupt'),
      );
      return;
    }
    _pump.send(replyEvent('interrupt', {'running': running}));
  }

  void _status(String id) {
    final node = writer.tree.get(SessionPath.parse('meta/requests/$id'));
    if (node is! Map<String, Object?>) {
      _pump.send(replyEvent(id, {'state': 'not-admitted'}));
      return;
    }
    _pump.send(replyEvent(id, _recorded(node['state']! as String, node)));
  }
}

/// The reply fields for a recorded request: its state and any outcome or
/// reason.
Map<String, Object?> _recorded(String state, Map<String, Object?> node) => {
  'state': state,
  'outcome': ?node['outcome'],
  'reason': ?node['reason'],
};

/// The reason a `result` read failed, without its path.
String _readFailure(Object error) => switch (error) {
  ResultError(:final message) => message,
  FileSystemException(:final message, :final osError) => [
    message,
    ?osError?.message,
  ].where((s) => s.isNotEmpty).join(': '),
  _ => error.runtimeType.toString(),
};
