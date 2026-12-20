import 'events.dart';

/// What ended a wait for input.
enum WaitResult { input, resize, timeout, stop }

/// One unit of a read, in the order the terminal delivered it.
sealed class ReadUnit {
  const ReadUnit();
}

/// Input bytes (UTF-8) from consecutive key records or one `read`.
final class BytesUnit extends ReadUnit {
  const BytesUnit(this.bytes);
  final List<int> bytes;
}

/// A Windows buffer-size record.
final class ResizeUnit extends ReadUnit {
  const ResizeUnit(this.columns, this.rows);
  final int columns;
  final int rows;
}

/// The platform side of the reader: blocking waits, reads, the resize wake
/// and the handoff to the client. Every call is synchronous; the reader runs
/// in its own isolate.
abstract interface class ReaderPort {
  /// The injected clock.
  Duration now();

  /// Whether resize notifications arrive as records inside reads (Windows)
  /// rather than through [takeResize] (Linux `SIGWINCH` wake pipe).
  bool get resizeInRecords;

  /// Whether the terminal's input is empty now: on Windows
  /// `GetNumberOfConsoleInputEvents` reports 0, on POSIX a zero-timeout
  /// `poll` reports nothing to read.
  bool inputEmpty();

  /// One read of what is available: at most 512 console records on
  /// Windows, one `read` on POSIX.
  List<ReadUnit> read();

  /// Drains the resize wake and returns the current size, or null when no
  /// wake is pending.
  (int, int)? takeResize();

  /// Waits for input, a resize wake or stop, at most [timeout] when given.
  WaitResult waitForInput(Duration? timeout);

  /// Hands one batch of tokens to the client.
  void send(List<InputToken> batch);

  /// Batches the client has acknowledged since the last call.
  int takeAcks();

  /// Waits until the client acknowledges a batch; returns how many it
  /// acknowledged, or -1 on stop. Time spent here is not input wait.
  int waitForCredit();
}

/// The reader's ordering and timing rules, independent of the platform.
///
/// - A trailing ESC is held back and sent with the bytes acquired after it,
///   or as `esc-timeout` once the reader has waited on input for [escWait]
///   with nothing acquired. Waiting for handoff credit does not count.
/// - At most [maxUnacknowledged] batches are outstanding; with no credit the
///   reader neither reads nor runs the ESC clock.
/// - A resize goes ahead of a held ESC and never resolves it. Consecutive
///   resizes collapse into one latch.
/// - Reads from when credit runs out until the input is seen empty are
///   marked `after stall`.
final class ReaderCore {
  ReaderCore(
    this.port, {
    this.escWait = const Duration(milliseconds: 50),
    this.maxUnacknowledged = 4,
  });

  final ReaderPort port;
  final Duration escWait;
  final int maxUnacknowledged;

  var _unacknowledged = 0;
  var _stalled = false;
  Segment? _held;
  var _heldWaited = Duration.zero;
  (int, int)? _latch;

  /// Whether an ESC is held back.
  bool get holdsEsc => _held != null;

  /// Whether a resize is latched and not yet sent.
  bool get holdsResize => _latch != null;

  /// Runs until the port reports stop.
  void run() {
    while (true) {
      _unacknowledged -= port.takeAcks();
      if (_unacknowledged >= maxUnacknowledged) {
        _stalled = true;
        final acks = port.waitForCredit();
        if (acks < 0) return;
        _unacknowledged -= acks;
        continue;
      }
      if (!port.resizeInRecords) {
        final size = port.takeResize();
        if (size != null) _latch = size;
      }
      if (!port.inputEmpty()) {
        _readOnce();
        continue;
      }
      // The input is empty: later reads are fresh, and a latched resize
      // run is closed and sent before waiting.
      _stalled = false;
      final latch = _latch;
      if (latch != null) {
        _latch = null;
        _send([ResizeToken(latch.$1, latch.$2)]);
        continue;
      }
      final held = _held;
      final timeout = held == null ? null : escWait - _heldWaited;
      final before = port.now();
      final result = port.waitForInput(timeout);
      if (held != null) _heldWaited += port.now() - before;
      switch (result) {
        case WaitResult.stop:
          return;
        case WaitResult.timeout:
          if (held != null && _heldWaited >= escWait) {
            _held = null;
            _heldWaited = Duration.zero;
            _send([
              EscTimeoutToken(time: held.time, afterStall: held.afterStall),
            ]);
          }
        case WaitResult.input || WaitResult.resize:
          break;
      }
    }
  }

  void _readOnce() {
    final units = port.read();
    final time = port.now();
    final mark = _stalled;
    final empty = port.inputEmpty();
    if (empty) _stalled = false;
    final batch = <InputToken>[];
    for (final unit in units) {
      switch (unit) {
        case ResizeUnit(:final columns, :final rows):
          _latch = (columns, rows);
        case BytesUnit(:final bytes):
          if (bytes.isEmpty) continue;
          _flushLatch(batch);
          final segments = <Segment>[];
          final held = _held;
          if (held != null) {
            segments.add(held);
            _held = null;
            _heldWaited = Duration.zero;
          }
          if (bytes.last == 0x1b) {
            if (bytes.length > 1) {
              segments.add(
                Segment(
                  bytes.sublist(0, bytes.length - 1),
                  time: time,
                  afterStall: mark,
                ),
              );
            }
            _held = Segment(const [0x1b], time: time, afterStall: mark);
            _heldWaited = Duration.zero;
          } else {
            segments.add(Segment(bytes, time: time, afterStall: mark));
          }
          if (segments.isNotEmpty) batch.add(BytesToken(segments));
      }
    }
    // A run that ends the read stays latched while more records wait, so it
    // merges with resize records that start the next read.
    if (empty || !port.resizeInRecords) _flushLatch(batch);
    if (batch.isNotEmpty) _send(batch);
  }

  void _flushLatch(List<InputToken> batch) {
    final latch = _latch;
    if (latch == null) return;
    _latch = null;
    batch.add(ResizeToken(latch.$1, latch.$2));
  }

  void _send(List<InputToken> batch) {
    port.send(batch);
    _unacknowledged++;
    if (_unacknowledged >= maxUnacknowledged) _stalled = true;
  }
}
