import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:kehai/kehai.dart';
import 'package:test/test.dart';

import 'gated_sink.dart';
import 'rpc_support.dart';
import 'session_support.dart';

/// Stores [bytes] as the result of call [callId] in [rig]'s session: the
/// descriptor node and a settled call node whose `result.handle` names it.
///
/// Returns the handle.
Future<String> seedResult(
  RpcRig rig,
  List<int> bytes, {
  String callId = 'call-1',
}) async {
  final chunks = [
    for (var i = 0; i < bytes.length; i += 64 * 1024)
      bytes.sublist(
        i,
        i + 64 * 1024 > bytes.length ? bytes.length : i + 64 * 1024,
      ),
  ];
  final stored = await ResultStore(rig.writer.sessionDir)
      .storeResult(Stream.fromIterable(chunks));
  final descriptor = (stored as ResultComplete).descriptor;
  await rig.writer.recordResult(descriptor);
  await rig.writer.apply(
    rec(rig.writer.currentTurn, 'body/calls/k-$callId', Op.set, {
      'tool': 'bash',
      'version': 1,
      'callId': callId,
      'attempt': 'a1',
      'input': {'command': 'echo'},
      'status': 'ok',
      'result': {'handle': descriptor.handle, 'complete': true},
    }),
  );
  return descriptor.handle;
}

/// Stores [lines], each LF-terminated, as a result; returns the handle.
Future<String> seedLines(
  RpcRig rig,
  Iterable<String> lines, {
  String callId = 'call-1',
}) => seedResult(
  rig,
  utf8.encode(lines.map((l) => '$l\n').join()),
  callId: callId,
);

/// Sends `result {id, handle, from, lines}`.
void sendRead(
  RpcRig rig,
  String id,
  String handle, {
  int from = 1,
  int lines = 40,
}) => rig.send({
  'type': 'result',
  'id': id,
  'handle': handle,
  'from': from,
  'lines': lines,
});

/// The bytes the JSON-encoded `lines` of a reply take, as sent.
int encodedLinesSize(Map<String, Object?> reply) =>
    utf8.encode(jsonEncode(reply['lines'])).length;

/// The bytes [event] took on the wire, its newline included.
int wireSize(Map<String, Object?> event) =>
    utf8.encode(jsonEncode(event)).length + 1;

/// Every `reply` or `error` addressed to [to] so far.
List<Map<String, Object?>> answersTo(RpcRig rig, String to) => [
  for (final e in rig.events)
    if ((e['type'] == 'reply' || e['type'] == 'error') && e['to'] == to) e,
];

/// A chunk source a test controls: it can hold each read at a gate, fail a
/// chosen read, and counts what it delivered.
class TestChunks implements ResultChunks {
  /// Wraps [_inner]; with [gated] every read waits for [open].
  TestChunks(this._inner, {bool gated = false, this.failAt, this.shortAt})
    : _gate = gated ? Completer<void>() : null;

  final ResultChunks _inner;
  Completer<void>? _gate;

  /// The 1-based read that throws, or null.
  final int? failAt;

  /// Read number and byte count of one short read, or null.
  final (int, int)? shortAt;

  /// Reads started.
  int reads = 0;

  /// Bytes delivered.
  int delivered = 0;

  /// The largest single read asked for.
  int largestAsk = 0;

  /// Whether [close] ran.
  bool closed = false;

  final Completer<void> _waiting = Completer<void>();

  /// Completes when a read first waits at the gate.
  Future<void> get waiting => _waiting.future;

  /// Opens the gate for every read from now on.
  void open() {
    final gate = _gate;
    _gate = null;
    if (gate != null && !gate.isCompleted) gate.complete();
  }

  @override
  Future<List<int>> read(int maxBytes) async {
    reads++;
    if (maxBytes > largestAsk) largestAsk = maxBytes;
    final gate = _gate;
    if (gate != null) {
      if (!_waiting.isCompleted) _waiting.complete();
      await gate.future;
    }
    if (reads == failAt) {
      throw const FileSystemException('read failed', '', OSError('EIO', 5));
    }
    var ask = maxBytes;
    if (shortAt case (final at, final bytes) when at == reads) ask = bytes;
    final chunk = await _inner.read(ask);
    delivered += chunk.length;
    return chunk;
  }

  @override
  Future<void> close() async {
    closed = true;
    await _inner.close();
  }
}

/// An [OpenResult] that wraps each opened result in a [TestChunks] made by
/// [make], recording them in [opened] in order.
final class TestOpener {
  /// Creates the opener.
  TestOpener([TestChunks Function(ResultChunks inner, int index)? make])
    : _make = make ?? ((inner, _) => TestChunks(inner));

  final TestChunks Function(ResultChunks inner, int index) _make;

  /// Every source opened, in order.
  final List<TestChunks> opened = [];

  /// Opens [file] through [make].
  Future<ResultChunks> call(File file) async {
    final chunks = _make(await openResultChunks(file), opened.length);
    opened.add(chunks);
    // A read left at its gate holds the file open; let it finish before
    // the test's directories are deleted (Windows refuses open files).
    addTearDown(() async {
      chunks.open();
      await until(() => chunks.closed);
    });
    return chunks;
  }
}

/// A clock for read deadlines that moves only when [elapse] is called.
final class FakeClock {
  Duration _now = Duration.zero;
  final List<_FakeTimer> _timers = [];

  /// Starts a timer on this clock; a [StartTimer].
  Timer start(Duration duration, void Function() fire) {
    final timer = _FakeTimer(_now + duration, fire);
    _timers.add(timer);
    return timer;
  }

  /// The timers started and not yet fired or cancelled.
  int get active => _timers.where((t) => t.isActive).length;

  /// Moves the clock by [duration] and fires every timer now due.
  void elapse(Duration duration) {
    _now += duration;
    for (final timer in _timers.toList()) {
      if (timer.isActive && timer.due <= _now) timer.fire();
    }
  }
}

final class _FakeTimer implements Timer {
  _FakeTimer(this.due, this._callback);

  final Duration due;
  final void Function() _callback;
  bool _active = true;

  void fire() {
    _active = false;
    _callback();
  }

  @override
  void cancel() => _active = false;

  @override
  bool get isActive => _active;

  @override
  int get tick => 0;
}

/// The stored bytes of [handle].
List<int> storedBytes(RpcRig rig, String handle) => resolveHandle(
  rig.writer.tree,
  rig.writer.sessionDir,
  handle,
).file.readAsBytesSync();

/// A source of [length] bytes of [byte], made as asked, standing in for
/// [replaces], the stored file's source, which it closes.
final class EndlessChunks implements ResultChunks {
  /// Creates the source.
  EndlessChunks(this.replaces, this.length, {this.byte = 0x61});

  /// The real source this one stands in for.
  final ResultChunks replaces;

  /// Bytes in all.
  final int length;

  /// The byte repeated.
  final int byte;

  int _given = 0;

  @override
  Future<List<int>> read(int maxBytes) async {
    final n = maxBytes < length - _given ? maxBytes : length - _given;
    _given += n;
    return List<int>.filled(n, byte);
  }

  @override
  Future<void> close() => replaces.close();
}
