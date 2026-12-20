/// Copies to the system clipboard: one operation at a time, one waiting,
/// each under a 2 s deadline on the injected clock (design D15).
///
/// An operation builds its text a frame at a time, hands it to the route
/// and settles once: one notice, one release, and at most one start of the
/// waiting copy. A helper process, a helper start or an OSC 52 write the
/// operation began stays owned until its outcome is observed, whatever
/// settled the copy; while an owned one has outlived its deadline, new
/// copies are refused, so two never overlap.
library;

import 'dart:async';
import 'dart:convert';

import 'clipboard_routes.dart';

/// How long an operation may take, from its start to its settlement.
const copyDeadline = Duration(seconds: 2);

/// The copy notices.
abstract final class CopyNotices {
  static const unavailable =
      "copy unavailable: hold Shift while selecting to use the terminal's "
      'own selection';
  static const timedOut = 'copy failed: timed out';
  static const helperNotResponding =
      'copy failed: clipboard helper not responding';
  static const helperRejected =
      'copy failed: clipboard helper did not accept the text';
  static const busy = 'copy failed: the clipboard is busy or unavailable';
  static const busyNotReleased =
      'copy failed: the clipboard is busy or unavailable and was not released';
  static const droppedNotReleased =
      'copy dropped: the clipboard was not released';
  static const stillNotReleased =
      'copy refused: the clipboard is still not released';
  static const writeFailed = 'copy failed: could not write to the terminal';
  static const mayStillApply =
      'copy timed out; the terminal may still apply it';
  static const droppedOutput = 'copy dropped: terminal output not responding';
  static const outputNotResponding =
      'copy failed: terminal output not responding';
  static const selectionChanged = 'copy failed: the selection changed';
  static const notLoaded = 'copy failed: part of the selection is not loaded';
  static const startNotFinished =
      'clipboard helper start did not finish; it may still run';
  static const didNotExit = 'clipboard helper did not exit; it may still run';

  static String couldNotStart(String helper) =>
      'copy failed: $helper could not start';

  static String exitedWith(int status) =>
      'copy failed: clipboard helper exited with status $status';

  static String tooLarge(int limitBytes) =>
      'selection too large to copy (limit ${limitBytes >> 20} MiB)';

  /// The success notice for [characters] copied.
  static String copied(
    int characters, {
    bool escaped = false,
    bool released = true,
  }) => [
    'copied $characters characters',
    if (escaped) '; control characters escaped',
    if (!released) ', but the clipboard was not released',
  ].join();
}

/// The text a copy hands over, built a frame at a time.
abstract interface class CopyPayload {
  /// Starts building for a route that takes at most [limitBytes].
  void begin(int limitBytes);

  /// One frame's work: null while still building.
  PayloadResult? step();

  /// Whether the selection changed since it was taken.
  bool get changed;
}

/// What building a payload gave.
sealed class PayloadResult {
  const PayloadResult();
}

/// The text to hand over.
final class PayloadText extends PayloadResult {
  const PayloadText(
    this.text, {
    required this.characters,
    this.escaped = false,
  });

  final String text;

  /// The characters the notice counts.
  final int characters;

  /// Whether the text is in the escaped form.
  final bool escaped;
}

/// Nothing to hand over, and why.
final class PayloadRefused extends PayloadResult {
  const PayloadRefused(this.notice);

  final String notice;
}

enum _Phase { building, handed }

final class _Op {
  _Op(this.payload, this.deadline);

  final CopyPayload payload;
  final Duration deadline;
  var phase = _Phase.building;
  var settled = false;
  var expired = false;

  // The helper route.
  var starting = false;
  HelperProcess? process;
  var exited = false;
  var inputDone = false;
  String? success;

  // The OSC 52 route: the write or the recovery write is outstanding.
  var writing = false;
  var recovering = false;

  /// Whether the operation still owns a process, a start or a write.
  bool get owns =>
      starting || (process != null && !exited) || writing || recovering;
}

/// The clipboard copier for one client run.
final class Copier {
  Copier({
    required this.route,
    required this.clock,
    required this.notice,
    this.outputLost,
  });

  final ClipboardRoute route;

  /// The client clock deadlines are measured on.
  final Duration Function() clock;

  /// Shows a notice in the dock.
  final void Function(String) notice;

  /// Called once when the output is given up after a failed recovery
  /// write: the client shuts down with a nonzero status.
  final void Function()? outputLost;

  _Op? _current;
  CopyPayload? _waiting;
  int? _unreleasedThread;
  var _outputHeld = false;
  var _outputGone = false;
  var _repaintOwed = false;
  var _stopping = false;
  void Function()? _discharged;

  /// Whether a copy is waiting behind the running one.
  bool get hasWaiting => _waiting != null;

  /// Whether a copy is running or still owns what it started.
  bool get busy => _current != null;

  /// Whether the running copy builds its text in frames.
  bool get needsFrame {
    final op = _current;
    return op != null && !op.settled && op.phase == _Phase.building;
  }

  /// When the running copy's deadline passes, or null.
  Duration? get nextWake {
    final op = _current;
    return op == null || op.expired ? null : op.deadline;
  }

  /// Asks for a copy of [payload].
  void request(CopyPayload payload) {
    if (_stopping || _outputGone) return;
    final route = this.route;
    if (route is NoClipboard ||
        (route is HelperClipboard && !route.qualified)) {
      notice(CopyNotices.unavailable);
      return;
    }
    final op = _current;
    if (op != null && op.expired) {
      notice(
        route is Osc52Clipboard
            ? CopyNotices.outputNotResponding
            : CopyNotices.helperNotResponding,
      );
      return;
    }
    if (op != null) {
      _waiting = payload;
      return;
    }
    _start(payload);
  }

  /// One frame: the deadline, then a slice of the running copy's text.
  void frame() {
    tick();
    final op = _current;
    if (op == null || op.settled || op.phase != _Phase.building) return;
    final result = op.payload.step();
    switch (result) {
      case null:
        return;
      case PayloadRefused(:final notice):
        _settle(op, notice);
      case PayloadText():
        _handOver(op, result);
    }
  }

  /// Settles a running copy whose deadline passed.
  void tick() {
    final op = _current;
    if (op == null || op.expired || clock() < op.deadline) return;
    op.expired = true;
    if (op.settled) {
      // Settled by an input failure while its process still runs: the
      // waiting copy is dropped and new copies are refused until the exit.
      _waiting = null;
      return;
    }
    if (op.writing) {
      _settle(
        op,
        CopyNotices.mayStillApply,
        dropped: CopyNotices.droppedOutput,
      );
    } else if (op.recovering) {
      _settle(op, CopyNotices.writeFailed, dropped: CopyNotices.droppedOutput);
    } else if (op.starting || (op.process != null && !op.exited)) {
      op.process?.kill();
      _settle(op, CopyNotices.timedOut, dropped: '');
    } else {
      // Still building, or exited with status 0 while its input is pending.
      _settle(op, CopyNotices.timedOut);
    }
  }

  /// Whether a frame may be written now. A frame held back while an OSC 52
  /// write is outstanding owes a full repaint.
  bool admitFrame() {
    if (_outputGone) return false;
    if (_outputHeld) {
      _repaintOwed = true;
      return false;
    }
    return true;
  }

  /// Stops copying for shutdown: settles the running copy, kills its
  /// helper, drops the waiting copy and waits for what is owned until
  /// [guard] completes. Returns the notes for the exit printout.
  Future<List<String>> shutdown(Future<void> guard) async {
    _stopping = true;
    _waiting = null;
    final op = _current;
    if (op == null) return const [];
    op.settled = true;
    if (op.process != null && !op.exited) op.process!.kill();
    if (!op.owns) return const [];
    final done = Completer<void>();
    _discharged = () {
      if (!done.isCompleted) done.complete();
    };
    await Future.any([done.future, guard]);
    if (!op.owns || op.writing || op.recovering) return const [];
    return [
      op.starting ? CopyNotices.startNotFinished : CopyNotices.didNotExit,
    ];
  }

  void _start(CopyPayload payload) {
    final op = _Op(payload, clock() + copyDeadline);
    _current = op;
    payload.begin(route.limitBytes);
  }

  void _handOver(_Op op, PayloadText text) {
    if (op.payload.changed) {
      _settle(op, CopyNotices.selectionChanged);
      return;
    }
    op.phase = _Phase.handed;
    switch (route) {
      case HelperClipboard(:final name, :final start):
        _startHelper(op, name, start, text);
      case WindowsClipboard(:final api):
        _windows(op, api, text);
      case Osc52Clipboard(:final output):
        _osc52(op, output, text);
      case NoClipboard():
        _settle(op, CopyNotices.unavailable);
    }
  }

  // The helper route.

  void _startHelper(
    _Op op,
    String name,
    Future<HelperProcess> Function() start,
    PayloadText text,
  ) {
    op.starting = true;
    op.success = CopyNotices.copied(text.characters, escaped: text.escaped);
    final Future<HelperProcess> started;
    try {
      started = start();
    } on Object {
      op.starting = false;
      _settle(op, CopyNotices.couldNotStart(name));
      return;
    }
    started.then(
      (process) => _started(op, process, text.text),
      onError: (Object _) {
        op.starting = false;
        if (op.settled) {
          _discharge(op);
        } else {
          _settle(op, CopyNotices.couldNotStart(name));
        }
      },
    );
  }

  void _started(_Op op, HelperProcess process, String text) {
    op.starting = false;
    op.process = process;
    process.exitCode.then((status) => _exited(op, status));
    if (op.settled) {
      // Started after the deadline or during shutdown: never written to.
      process.kill();
      return;
    }
    if (op.payload.changed) {
      _settle(op, CopyNotices.selectionChanged);
      process.kill();
      return;
    }
    Future<void> input() async {
      await process.write(utf8.encode(text));
      await process.close();
    }

    input().then(
      (_) => _inputDone(op),
      onError: (Object _) => _inputFailed(op),
    );
  }

  void _inputDone(_Op op) {
    op.inputDone = true;
    if (op.settled || !op.exited) return;
    _settle(op, op.success!);
  }

  void _inputFailed(_Op op) {
    if (op.settled) return;
    _settle(op, CopyNotices.helperRejected);
    if (!op.exited) op.process?.kill();
  }

  void _exited(_Op op, int status) {
    op.exited = true;
    if (op.settled) {
      _discharge(op);
    } else if (status != 0) {
      _settle(op, CopyNotices.exitedWith(status));
    } else if (op.inputDone) {
      _settle(op, op.success!);
    }
    // Status 0 with its input still pending waits for the input or the
    // deadline.
  }

  // The Win32 route.

  void _windows(_Op op, Win32Clipboard api, PayloadText text) {
    final thread = api.currentThread();
    if (_unreleasedThread == thread) {
      if (!api.close()) {
        _settle(op, CopyNotices.stillNotReleased);
        return;
      }
      _unreleasedThread = null;
    }
    final window = api.createWindow();
    if (window == 0) {
      _settle(op, CopyNotices.busy);
      return;
    }
    final String notice;
    String? dropped;
    try {
      if (!api.open(window)) {
        notice = _unreleasedThread == null
            ? CopyNotices.busy
            : CopyNotices.stillNotReleased;
      } else {
        _unreleasedThread = null;
        final transferred = api.empty() && api.setText(text.text);
        final released = api.close();
        if (!released) {
          _unreleasedThread = thread;
          dropped = CopyNotices.droppedNotReleased;
        }
        notice = transferred
            ? CopyNotices.copied(
                text.characters,
                escaped: text.escaped,
                released: released,
              )
            : released
            ? CopyNotices.busy
            : CopyNotices.busyNotReleased;
      }
    } finally {
      api.destroyWindow(window);
    }
    _settle(op, notice, dropped: dropped);
  }

  // The OSC 52 route.

  void _osc52(_Op op, ClipboardOutput output, PayloadText text) {
    final sequence = '\x1b]52;c;${base64.encode(utf8.encode(text.text))}\x07';
    op.writing = true;
    _outputHeld = true;
    output
        .write(sequence)
        .then(
          (_) {
            op.writing = false;
            _outputHeld = false;
            if (op.settled) {
              // A stalled write completed: no notice, no copy, a repaint.
              _repaintOwed = false;
              output.repaint();
              _discharge(op);
              return;
            }
            if (_repaintOwed) {
              _repaintOwed = false;
              output.repaint();
            }
            _settle(
              op,
              CopyNotices.copied(text.characters, escaped: text.escaped),
            );
          },
          onError: (Object _) {
            op.writing = false;
            op.recovering = true;
            output.recover().then(
              (_) {
                op.recovering = false;
                _outputHeld = false;
                _repaintOwed = false;
                if (op.settled) {
                  _discharge(op);
                } else {
                  _settle(op, CopyNotices.writeFailed);
                }
              },
              onError: (Object _) {
                op.recovering = false;
                _outputGone = true;
                _waiting = null;
                op.settled = true;
                _discharge(op);
                outputLost?.call();
              },
            );
          },
        );
  }

  // Settling.

  /// Settles [op] once with [shown]. A non-null [dropped] drops the
  /// waiting copy, with that notice unless it is empty.
  void _settle(_Op op, String shown, {String? dropped}) {
    if (op.settled) return;
    op.settled = true;
    notice(shown);
    if (dropped != null) {
      if (_waiting != null && dropped.isNotEmpty) notice(dropped);
      _waiting = null;
    }
    _release(op);
  }

  /// Frees the copier once [op] owns nothing, and starts the waiting copy.
  void _release(_Op op) {
    if (op.owns || !identical(_current, op)) return;
    _current = null;
    _discharged?.call();
    final next = _waiting;
    _waiting = null;
    if (next != null && !_stopping && !_outputGone) _start(next);
  }

  /// A settled operation's outcome arrived: it may own nothing now.
  void _discharge(_Op op) => _release(op);
}
