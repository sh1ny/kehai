/// `binding`: nocterm's binding started without `runApp` on the real
/// terminal (gate G3).
library;

import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:kehai/src/tui/app/terminal_session.dart';
import 'package:kehai/src/tui/input/events.dart';
import 'package:kehai/src/tui/keys/key_map.dart';
import 'package:kehai/src/tui/terminal/posix_terminal_mode.dart';
import 'package:kehai/src/tui/terminal/windows_console_mode.dart';
import 'package:nocterm/nocterm.dart' show NoctermTester, Size;

import 'clipped_rows.dart';
import 'evidence.dart';
import 'keys.dart';
import 'live_input.dart';

const _enterAlt = '\x1b[?1049h';
const _leaveAlt = '\x1b[?1049l';
const _showCursor = '\x1b[?25h';

/// The input modes now: termios of standard input on Linux, the console
/// modes on Windows.
String inputModes() {
  if (Platform.isWindows) {
    final modes = Kernel32ConsoleModes();
    return 'in=${modes.input} out=${modes.output}';
  }
  return hex(LibcTerminalSettings().read().bytes);
}

/// Every path under `~/.nocterm`, or null when it does not exist.
List<String>? noctermFiles() {
  final home =
      Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'];
  if (home == null) return null;
  final dir = Directory('$home${Platform.pathSeparator}.nocterm');
  if (!dir.existsSync()) return null;
  return [for (final e in dir.listSync(recursive: true)) e.path]..sort();
}

/// The TCP listening sockets this process holds.
Future<Set<String>> ownListeners() async {
  if (Platform.isWindows) {
    final r = await Process.run('netstat', ['-ano', '-p', 'TCP']);
    return {
      for (final line in '${r.stdout}'.split('\n'))
        if (line.contains('LISTENING') && line.trim().endsWith(' $pid'))
          line.trim(),
    };
  }
  final r = await Process.run('ss', ['-ltnpH']);
  return {
    for (final line in '${r.stdout}'.split('\n'))
      if (line.contains('pid=$pid,')) line.trim(),
  };
}

/// Paints rows 3 to 6 of ten lines into a 12×4 box at row 1 and reads them
/// back; lines wider than the box are clipped.
Future<Map<String, Object?>> clippedRowsCheck() => Isolate.run(() async {
  final tester = await NoctermTester.create(size: const Size(20, 6));
  try {
    final lines = [for (var i = 0; i < 10; i++) 'row $i ${'#' * 30}'];
    await tester.pumpComponent(ClippedRows(lines: lines, first: 3));
    final state = tester.terminalState;
    final rows = [
      for (var y = 0; y < 6; y++) state.getTextAt(0, y, length: 20) ?? '',
    ];
    return {'rows': rows};
  } finally {
    tester.dispose();
  }
});

/// Whether [rows] show what [clippedRowsCheck] paints: ten 36-character
/// lines from the fourth on, in a 20×6 area, so rows 3 to 8, each cut at
/// column 20.
bool clippedRowsPass(List<String> rows) =>
    rows.length == 6 &&
    [for (var i = 0; i < 6; i++) rows[i] == 'row ${3 + i} ${'#' * 14}']
        .every((ok) => ok);

/// The child run that ends in an uncaught error; the parent checks the
/// terminal afterwards.
Future<int> bindingChild() async {
  final restore = Platform.isWindows
      ? enterReaderConsoleMode(Kernel32ConsoleModes())
      : enterReaderInputMode(LibcTerminalSettings());
  final backend = KehaiBackend(
    write: stdout.write,
    size: () => Size(
      stdout.terminalColumns.toDouble(),
      stdout.terminalLines.toDouble(),
    ),
  );
  try {
    await TerminalSession.run(backend, restoreInput: restore, (session) async {
      Timer(const Duration(milliseconds: 200), () {
        throw StateError('forced uncaught error');
      });
      await Completer<void>().future;
    });
  } on StateError {
    await stdout.flush();
    return 3;
  }
  return 0;
}

/// Runs the G3 checks on the terminal.
Future<void> runBinding(Evidence evidence, LoggedOutput output) async {
  final filesBefore = noctermFiles();
  final listenersBefore = await ownListeners();
  final modesBefore = inputModes();

  final clipped = await clippedRowsCheck();
  final rows = (clipped['rows'] as List).cast<String>();
  evidence.check(
    'a custom render object paints a clipped row range',
    pass: clippedRowsPass(rows),
    detail: clipped,
  );

  final input = await LiveInput.open(output);
  var columns = stdout.terminalColumns;
  var lines = stdout.terminalLines;
  final backend = KehaiBackend(
    write: output.write,
    size: () => Size(columns.toDouble(), lines.toDouble()),
  );
  final session = await TerminalSession.start(backend);
  final events = StreamIterator(input.events);
  output.write('\x1b[$lines;1Hpress Ctrl+G, then Enter');

  // Ctrl+G must reach no action and draw nothing.
  KeyEvent? ctrlG;
  var drawnAfter = 0;
  while (await events.moveNext().timeout(
    const Duration(seconds: 60),
    onTimeout: () => false,
  )) {
    final event = events.current.event;
    if (event is ResizeEvent) {
      columns = event.columns;
      lines = event.rows;
      session.handle(event);
      continue;
    }
    if (event is! KeyEvent) continue;
    if (event.key == Key.enter) break;
    if (event.ctrl && event.char == 'g') {
      ctrlG = event;
      final before = output.log.length;
      session.handle(event);
      await Future<void>.delayed(const Duration(milliseconds: 500));
      drawnAfter = output.log.length - before;
    }
  }
  final actions = ctrlG == null
      ? null
      : {for (final l in InputLayer.values) l.name: route(ctrlG, l)?.action};
  evidence.check(
    'Ctrl+G inert',
    pass:
        ctrlG != null &&
        actions!.values.every((a) => a == null) &&
        drawnAfter == 0,
    detail: {
      'arrived': ctrlG != null,
      'actions': actions?.map((k, v) => MapEntry(k, v?.name)),
      'bytes_drawn_after': drawnAfter,
    },
  );
  evidence.columns = columns;
  evidence.rows = lines;

  final listening = (await ownListeners()).difference(listenersBefore);
  evidence.check(
    'no listening socket created by the process',
    pass: listening.isEmpty,
    detail: listening.isEmpty ? null : listening.toList(),
  );

  final mark = output.log.length;
  await events.cancel();
  await session.stop();
  await input.close();
  final tail = String.fromCharCodes(output.log.toBytes().sublist(mark));
  evidence.check(
    'terminal restored after a normal exit',
    pass:
        tail.contains(_leaveAlt) &&
        tail.contains(_showCursor) &&
        inputModes() == modesBefore,
    detail: {'input_modes_restored': inputModes() == modesBefore},
  );

  final child = await Process.start(Platform.resolvedExecutable, [
    if (!Platform.script.path.endsWith('.exe') &&
        Platform.script.scheme == 'file' &&
        Platform.script.path.endsWith('.dart'))
      Platform.script.toFilePath(),
    'binding-child',
  ], mode: ProcessStartMode.inheritStdio);
  final code = await child.exitCode;
  evidence.check(
    'terminal restored after a forced uncaught error',
    pass: code == 3 && inputModes() == modesBefore,
    detail: {'child_exit': code},
  );

  evidence.check(
    'no file under ~/.nocterm',
    pass: _sameList(noctermFiles(), filesBefore),
  );
  evidence.check(
    'binding drew a frame without runApp',
    pass: String.fromCharCodes(output.log.toBytes()).contains(_enterAlt),
  );
}

bool _sameList(List<String>? a, List<String>? b) {
  if (a == null || b == null) return a == b;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
