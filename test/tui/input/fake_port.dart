import 'dart:convert';

import 'package:kehai/src/tui/input/events.dart';
import 'package:kehai/src/tui/input/reader.dart';

/// Something the terminal delivers at a time on the fake clock.
final class Arrival {
  Arrival.text(int ms, String text)
    : at = Duration(milliseconds: ms),
      bytes = utf8.encode(text),
      resize = null;

  Arrival.resize(int ms, int columns, int rows)
    : at = Duration(milliseconds: ms),
      bytes = null,
      resize = (columns, rows);

  final Duration at;
  final List<int>? bytes;
  final (int, int)? resize;
}

/// A scripted terminal and client for [ReaderCore], on a fake clock.
///
/// On Windows each byte and each resize is one console record, and a read
/// takes at most [recordsPerRead]. On POSIX a read takes at most
/// [bytesPerRead] and resizes come through the wake pipe.
final class FakePort implements ReaderPort {
  FakePort({
    required this.windows,
    required List<Arrival> arrivals,
    this.recordsPerRead = 512,
    this.bytesPerRead = 4096,
    this.autoAck = true,
    List<int> ackTimesMs = const [],
  }) : _arrivals = _stableByTime(arrivals),
       _ackTimes = [for (final ms in ackTimesMs) Duration(milliseconds: ms)];

  final bool windows;
  final int recordsPerRead;
  final int bytesPerRead;
  final bool autoAck;

  final List<Arrival> _arrivals;
  final List<Duration> _ackTimes;
  var _now = Duration.zero;
  // Delivered, unread input: an int byte or a (columns, rows) record.
  final _buffer = <Object>[];
  (int, int)? _wake;
  var _autoAcks = 0;

  /// Every batch sent, with the clock when it was sent.
  final sent = <(Duration, List<InputToken>)>[];

  /// The number of units of each read, with its time.
  final reads = <(Duration, int)>[];

  /// The most bytes waiting in the wake pipe at once (POSIX); a pending wake
  /// is one byte, since a write that finds the pipe full is skipped.
  var maxWakeBytes = 0;

  List<InputToken> get tokens => [for (final (_, b) in sent) ...b];

  void _deliver() {
    while (_arrivals.isNotEmpty && _arrivals.first.at <= _now) {
      final a = _arrivals.removeAt(0);
      if (a.resize != null) {
        if (windows) {
          _buffer.add(a.resize!);
        } else {
          _wake = a.resize;
          maxWakeBytes = 1;
        }
      } else {
        _buffer.addAll(a.bytes!);
      }
    }
  }

  @override
  Duration now() => _now;

  @override
  bool get resizeInRecords => windows;

  @override
  bool inputEmpty() {
    _deliver();
    return _buffer.isEmpty;
  }

  @override
  List<ReadUnit> read() {
    _deliver();
    final limit = windows ? recordsPerRead : bytesPerRead;
    final n = _buffer.length < limit ? _buffer.length : limit;
    final taken = _buffer.sublist(0, n);
    _buffer.removeRange(0, n);
    reads.add((_now, n));
    final units = <ReadUnit>[];
    var run = <int>[];
    for (final item in taken) {
      if (item is int) {
        run.add(item);
      } else {
        if (run.isNotEmpty) units.add(BytesUnit(run));
        run = <int>[];
        final (c, r) = item as (int, int);
        units.add(ResizeUnit(c, r));
      }
    }
    if (run.isNotEmpty) units.add(BytesUnit(run));
    return units;
  }

  @override
  (int, int)? takeResize() {
    _deliver();
    final w = _wake;
    _wake = null;
    return w;
  }

  @override
  WaitResult waitForInput(Duration? timeout) {
    _deliver();
    if (_buffer.isNotEmpty) return WaitResult.input;
    if (_wake != null) return WaitResult.resize;
    if (_arrivals.isEmpty) {
      if (timeout == null) return WaitResult.stop;
      _now += timeout;
      return WaitResult.timeout;
    }
    final next = _arrivals.first;
    if (timeout != null && _now + timeout < next.at) {
      _now += timeout;
      return WaitResult.timeout;
    }
    _now = next.at;
    _deliver();
    return _buffer.isNotEmpty ? WaitResult.input : WaitResult.resize;
  }

  @override
  void send(List<InputToken> batch) {
    sent.add((_now, batch));
    if (autoAck) _autoAcks++;
  }

  @override
  int takeAcks() {
    var n = _autoAcks;
    _autoAcks = 0;
    while (_ackTimes.isNotEmpty && _ackTimes.first <= _now) {
      _ackTimes.removeAt(0);
      n++;
    }
    return n;
  }

  @override
  int waitForCredit() {
    if (_ackTimes.isEmpty) return -1;
    _now = _ackTimes.first;
    return takeAcks();
  }
}

List<Arrival> _stableByTime(List<Arrival> arrivals) {
  final indexed = [for (var i = 0; i < arrivals.length; i++) (i, arrivals[i])];
  indexed.sort((x, y) {
    final c = x.$2.at.compareTo(y.$2.at);
    return c != 0 ? c : x.$1.compareTo(y.$1);
  });
  return [for (final (_, a) in indexed) a];
}

/// Runs a reader over [port] and returns it.
ReaderCore runReader(FakePort port) {
  final core = ReaderCore(port);
  core.run();
  return core;
}
