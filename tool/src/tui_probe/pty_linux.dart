/// The Linux PTY checks of `keys` (gate G1): a pseudo-terminal driven by the
/// production backend, with signal processing and `IXON` initially on.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:kehai/src/tui/app/terminal_session.dart';
import 'package:kehai/src/tui/input/decoder.dart';
import 'package:kehai/src/tui/input/events.dart';
import 'package:kehai/src/tui/input/reader_isolate.dart';
import 'package:kehai/src/tui/keys/key_map.dart';
import 'package:kehai/src/tui/terminal/posix_terminal_mode.dart';
import 'package:nocterm/nocterm.dart' show Size;

import 'evidence.dart';
import 'keys.dart';
import 'live_input.dart';

const _oRdwr = 0x2;
const _oNoctty = 0x100;
const _oNonblock = 0x800;
const _tiocswinsz = 0x5414;

final _lib = DynamicLibrary.process();
final _openpt = _lib.lookupFunction<Int32 Function(Int32), int Function(int)>(
  'posix_openpt',
);
final _grantpt = _lib.lookupFunction<Int32 Function(Int32), int Function(int)>(
  'grantpt',
);
final _unlockpt = _lib.lookupFunction<Int32 Function(Int32), int Function(int)>(
  'unlockpt',
);
final _ptsname = _lib
    .lookupFunction<Pointer<Utf8> Function(Int32), Pointer<Utf8> Function(int)>(
      'ptsname',
    );
final _open = _lib
    .lookupFunction<
      Int32 Function(Pointer<Utf8>, Int32),
      int Function(Pointer<Utf8>, int)
    >('open');
final _close = _lib.lookupFunction<Int32 Function(Int32), int Function(int)>(
  'close',
);
final _read = _lib
    .lookupFunction<
      IntPtr Function(Int32, Pointer<Uint8>, IntPtr),
      int Function(int, Pointer<Uint8>, int)
    >('read');
final _write = _lib
    .lookupFunction<
      IntPtr Function(Int32, Pointer<Uint8>, IntPtr),
      int Function(int, Pointer<Uint8>, int)
    >('write');
final _ioctl = _lib
    .lookupFunction<
      Int32 Function(Int32, UnsignedLong, Pointer<Uint16>),
      int Function(int, int, Pointer<Uint16>)
    >('ioctl');

/// One pseudo-terminal: the master side, and the slave path for the child.
final class Pty {
  Pty._(this.master, this.slavePath, this._slaveFd);

  factory Pty.open({required int columns, required int rows}) {
    final master = _openpt(_oRdwr | _oNoctty);
    if (master < 0 || _grantpt(master) != 0 || _unlockpt(master) != 0) {
      throw StateError('cannot open a pseudo-terminal');
    }
    final path = _ptsname(master).toDartString();
    // The probe keeps the slave open too, to read its settings and so the
    // master never sees a hang-up between children.
    final p = path.toNativeUtf8();
    final slave = _open(p, _oRdwr | _oNoctty);
    malloc.free(p);
    final pty = Pty._(master, path, slave);
    pty.resize(columns, rows);
    return pty;
  }

  final int master;
  final String slavePath;
  final int _slaveFd;
  final _output = BytesBuilder(copy: true);

  /// Everything the child wrote to the terminal so far.
  String get output => latin1.decode(_output.toBytes());

  /// The slave's current settings.
  String settings() => hex(LibcTerminalSettings(fd: _slaveFd).read().bytes);

  /// Sets the window size; the kernel signals the foreground process group.
  void resize(int columns, int rows) {
    final size = calloc<Uint16>(4);
    size[0] = rows;
    size[1] = columns;
    _ioctl(master, _tiocswinsz, size);
    calloc.free(size);
  }

  void write(List<int> bytes) {
    final buffer = calloc<Uint8>(bytes.length);
    buffer.asTypedList(bytes.length).setAll(0, bytes);
    var done = 0;
    while (done < bytes.length) {
      final n = _write(master, buffer + done, bytes.length - done);
      if (n <= 0) break;
      done += n;
    }
    calloc.free(buffer);
  }

  /// Reads what the child wrote, without blocking.
  void drain() {
    final buffer = calloc<Uint8>(4096);
    // The master is read in non-blocking mode through a duplicate check:
    // poll is not needed because reads after O_NONBLOCK return at once.
    while (true) {
      final n = _read(master, buffer, 4096);
      if (n <= 0) break;
      _output.add(Uint8List.fromList(buffer.asTypedList(n)));
    }
    calloc.free(buffer);
  }

  void close() {
    _close(_slaveFd);
    _close(master);
  }
}

/// Sets O_NONBLOCK on [fd].
void _nonBlocking(int fd) {
  final fcntl = _lib
      .lookupFunction<
        Int32 Function(Int32, Int32, Int32),
        int Function(int, int, int)
      >('fcntl');
  final flags = fcntl(fd, 3, 0); // F_GETFL
  fcntl(fd, 4, flags | _oNonblock); // F_SETFL
}

/// The child's reports, read from its report file.
final class _Reports {
  _Reports(this.path);

  final String path;

  List<Map<String, Object?>> get all {
    final file = File(path);
    if (!file.existsSync()) return const [];
    return [
      for (final line in file.readAsLinesSync())
        if (line.trim().isNotEmpty)
          (jsonDecode(line) as Map).cast<String, Object?>(),
    ];
  }
}

/// A child probe on the PTY.
final class _Child {
  _Child._(this.pty, this.process, this.reports);

  final Pty pty;
  final Process process;
  final _Reports reports;
  var _seen = 0;

  static Future<_Child> start(
    Pty pty,
    String reportPath, {
    bool error = false,
  }) async {
    final script = Platform.script.toFilePath();
    final args = [
      if (script.endsWith('.dart')) script,
      'pty-child',
      reportPath,
      if (error) '--error',
    ];
    final process = await Process.start(
      'sh',
      [
        '-c',
        r'exec setsid -c -w "$@" <"$PTS" >"$PTS" 2>&1',
        'sh',
        Platform.resolvedExecutable,
        ...args,
      ],
      environment: {'PTS': pty.slavePath},
    );
    final child = _Child._(pty, process, _Reports(reportPath));
    await child.waitFor((r) => r['t'] == 'ready');
    return child;
  }

  /// Waits for a report matching [test] after the ones already seen. The
  /// deadline is only a hang guard.
  Future<Map<String, Object?>?> waitFor(
    bool Function(Map<String, Object?>) test, {
    Duration guard = _hangGuard,
  }) async {
    final watch = Stopwatch()..start();
    while (watch.elapsed < guard) {
      pty.drain();
      final all = reports.all;
      for (var i = _seen; i < all.length; i++) {
        if (test(all[i])) {
          _seen = i + 1;
          return all[i];
        }
      }
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    return null;
  }

  /// Reports after [from], once the child has reported [marker].
  Future<List<Map<String, Object?>>> until(String marker) async {
    final start = _seen;
    await waitFor((r) => r['t'] == 'key' && r['char'] == marker);
    return reports.all.sublist(start, _seen);
  }
}

String _h(String s) => hex(latin1.encode(s));

final _warningBytes = latin1.decode(utf8.encode(windowTooSmall));

/// How long any wait may take before it counts as hung. It only ends a
/// wait that would otherwise never end; no check passes or fails on time.
const _hangGuard = Duration(seconds: 60);

/// The child's exit code, or null when it did not exit within the hang
/// guard; a hung child is killed.
Future<int?> _exitOf(_Child child) async {
  try {
    return await child.process.exitCode.timeout(_hangGuard);
  } on TimeoutException {
    child.process.kill(ProcessSignal.sigkill);
    return null;
  }
}

/// Runs the PTY scenarios and writes their checks.
Future<void> runPtyChecks(Evidence evidence) async {
  final dir = Directory.systemTemp.createTempSync('kehai-tui-probe-');
  final pty = Pty.open(columns: 100, rows: 30);
  _nonBlocking(pty.master);
  final children = <_Child>[];
  try {
    final initial = pty.settings();
    final child = await _Child.start(pty, '${dir.path}/normal.jsonl');
    children.add(child);

    // Paste holding 0x03, then typed x; the turn is running and the draft
    // empty, so a Ctrl+C would interrupt.
    pty.write(latin1.encode('\x1b[200~a\x03b\x1b[201~x'));
    var got = await child.until('x');
    var pastes = got.where((r) => r['t'] == 'paste').toList();
    var interrupts = got.where((r) => r['t'] == 'interrupt').length;
    evidence.check(
      'PTY: pasted interrupt character',
      pass:
          pastes.length == 1 &&
          pastes.single['text'] == _h('a\x03b') &&
          interrupts == 0 &&
          got.indexOf(pastes.single) < got.length - 1,
      detail: {'reports': got},
    );

    // 0x03 outside a paste, then a marker key.
    pty.write(latin1.encode('\x03y'));
    got = await child.until('y');
    interrupts = got.where((r) => r['t'] == 'interrupt').length;
    evidence.check(
      'PTY: Ctrl+C outside a paste',
      pass: interrupts == 1,
      detail: {'reports': got},
    );

    // Paste holding 0x13 and 0x11.
    pty.write(latin1.encode('\x1b[200~a\x13b\x11c\x1b[201~z'));
    got = await child.until('z');
    pastes = got.where((r) => r['t'] == 'paste').toList();
    final keysBefore = got
        .where((r) => r['t'] == 'key' && r['char'] != 'z')
        .length;
    evidence.check(
      'PTY: pasted flow-control characters',
      pass:
          pastes.length == 1 &&
          pastes.single['text'] == _h('a\x13b\x11c') &&
          keysBefore == 0,
      detail: {'reports': got},
    );

    // Paste holding 0x13 alone, then typed w: the frame after w reaches
    // the master without Ctrl+Q.
    pty.write(latin1.encode('\x1b[200~\x13\x1b[201~w'));
    got = await child.until('w');
    final frame = got.lastWhere(
      (r) => r['t'] == 'key' && r['char'] == 'w',
      orElse: () => const {},
    )['frame'];
    var reached = false;
    final watch = Stopwatch()..start();
    while (watch.elapsed < _hangGuard && !reached) {
      pty.drain();
      reached = pty.output.contains('FRAME:$frame;');
      if (!reached) await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    pastes = got.where((r) => r['t'] == 'paste').toList();
    evidence.check(
      'PTY: pasted stop character without a restart character',
      pass:
          pastes.length == 1 &&
          pastes.single['text'] == _h('\x13') &&
          frame != null &&
          reached,
      detail: {'frame': frame, 'frame_reached_master': reached},
    );

    // Normal exit.
    pty.write(latin1.encode('Q'));
    await child.waitFor((r) => r['t'] == 'stopped');
    final normalCode = await _exitOf(child);
    final afterNormal = pty.settings();

    // Error exit.
    final failing = await _Child.start(
      pty,
      '${dir.path}/error.jsonl',
      error: true,
    );
    children.add(failing);
    pty.write(latin1.encode('E'));
    final errorCode = await _exitOf(failing);
    final afterError = pty.settings();
    evidence.check(
      'PTY: terminal settings restored',
      pass:
          normalCode == 0 &&
          afterNormal == initial &&
          errorCode != null &&
          errorCode != 0 &&
          afterError == initial,
      detail: {
        'normal_exit_code': normalCode,
        'error_exit_code': errorCode,
        if (normalCode == null || errorCode == null)
          'hang': 'a child did not exit within the hang guard and was killed',
      },
    );

    // Linux resize without keyboard input: an idle PTY at 100×30.
    pty.resize(100, 30);
    final idle = await _Child.start(pty, '${dir.path}/resize.jsonl');
    children.add(idle);
    final mark = pty.output.length;
    pty.resize(50, 10);
    final resize = await idle.waitFor((r) => r['t'] == 'resize');
    var warned = false;
    final w = Stopwatch()..start();
    while (w.elapsed < _hangGuard && !warned) {
      pty.drain();
      // The PTY output is read byte for byte as Latin-1; the warning goes
      // out as UTF-8.
      warned = pty.output.substring(mark).contains(_warningBytes);
      if (!warned) await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    pty.write(latin1.encode('Q'));
    final stopped = await idle.waitFor((r) => r['t'] == 'stopped');
    final idleCode = await _exitOf(idle);
    evidence.check(
      'PTY: Linux resize without keyboard input',
      pass:
          resize != null &&
          resize['columns'] == 50 &&
          resize['rows'] == 10 &&
          warned &&
          stopped != null &&
          stopped['guard_fired'] == false &&
          idleCode == 0,
      detail: {
        'resize': resize,
        'warning_drawn': warned,
        'stopped': stopped,
        'exit_code': idleCode,
      },
    );
    evidence.check('PTY: checks ran to the end', pass: true);
  } on Object catch (e) {
    // A fault in the probe or a hung child is a failed check, never a
    // crash before the evidence file is written.
    evidence.check(
      'PTY: checks ran to the end',
      pass: false,
      detail: {'error': '$e'},
    );
  } finally {
    for (final c in children) {
      c.process.kill(ProcessSignal.sigkill);
    }
    pty.close();
    dir.deleteSync(recursive: true);
  }
}

/// The child side: the production backend, reader, decoder and router on
/// the PTY, reporting to [reportPath].
Future<int> ptyChild(String reportPath, {required bool error}) async {
  final report = File(reportPath).openSync(mode: FileMode.append);
  void send(Map<String, Object?> r) {
    report.writeStringSync('${jsonEncode(r)}\n');
    report.flushSync();
  }

  // Everything runs inside the guarded zone, the input listener included:
  // an error that escaped it would end the main isolate while the reader
  // isolate is still blocked in its read, and the process would never
  // exit.
  final result = Completer<int>();
  Future<void> Function()? shutdown;
  var stopping = false;
  Future<void> stopOnce() async {
    if (stopping) return;
    stopping = true;
    await shutdown?.call();
  }

  runZonedGuarded(
    () async {
      final restore = enterReaderInputMode(LibcTerminalSettings());
      var columns = stdout.terminalColumns;
      var rows = stdout.terminalLines;
      final backend = KehaiBackend(
        write: stdout.write,
        size: () => Size(columns.toDouble(), rows.toDouble()),
      );
      final session = await TerminalSession.start(backend);
      stdout.write(enableReporting());
      final reader = await InputReader.start();
      final decoder = InputDecoder();
      final done = Completer<void>();
      var frame = 0;
      // An independent SIGINT is the Ctrl+C action too (C84).
      final sigint = ProcessSignal.sigint.watch().listen(
        (_) => send({'t': 'interrupt', 'via': 'signal'}),
      );

      final sub = reader.batches.listen((batch) {
        for (final token in batch) {
          for (final event in decoder.add(token)) {
            switch (event) {
              case PasteEvent(:final text):
                send({'t': 'paste', 'text': hex(utf8.encode(text))});
              case ResizeEvent(columns: final c, rows: final r):
                columns = c;
                rows = r;
                session.handle(event);
                send({'t': 'resize', 'columns': c, 'rows': r});
              case KeyEvent():
                // A running turn with an empty draft: Ctrl+C interrupts.
                final action = route(event, InputLayer.composer)?.action;
                if (action == KeyAction.cancel) {
                  send({'t': 'interrupt', 'via': 'key'});
                  continue;
                }
                if (event.char == 'Q' && !done.isCompleted) done.complete();
                if (event.char == 'E' && error) {
                  Timer.run(() => throw StateError('forced uncaught error'));
                }
                frame++;
                send({
                  't': 'key',
                  'char': event.char,
                  'id': identity(event),
                  'action': action?.name,
                  'frame': frame,
                });
                stdout.write('FRAME:$frame;');
              default:
                break;
            }
          }
        }
        reader.ack();
      });

      shutdown = () async {
        // The spec's 1 s hang guard on the reader's stop; the report says
        // whether it fired.
        var guardFired = false;
        await reader.stop().timeout(
          const Duration(seconds: 1),
          onTimeout: () => guardFired = true,
        );
        send({'t': 'stopped', 'guard_fired': guardFired});
        await sub.cancel();
        await sigint.cancel();
        stdout.write(disableReporting());
        await session.stop();
        restore();
        await stdout.flush();
        report.closeSync();
      };

      send({'t': 'ready'});
      await done.future;
      await stopOnce();
      if (!result.isCompleted) result.complete(0);
    },
    (e, s) async {
      await stopOnce();
      exit(3);
    },
  );
  return result.future;
}
