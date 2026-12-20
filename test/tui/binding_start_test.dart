import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:kehai/src/tui/app/terminal_session.dart';
import 'package:kehai/src/tui/input/events.dart';
import 'package:nocterm/nocterm.dart' show Size;
import 'package:test/test.dart';

// nocterm registers VM service extensions once per isolate, and a process
// starts one binding; each scenario runs its session in a fresh isolate.

const _enterAlt = '\x1b[?1049h';
const _leaveAlt = '\x1b[?1049l';
const _showCursor = '\x1b[?25h';

final class _Screen {
  final out = StringBuffer();
  var size = const Size(80, 24);
  late final backend = KehaiBackend(write: out.write, size: () => size);
}

/// Waits until [done] holds. Frames come from nocterm's own timers; the
/// deadline is only a hang guard.
Future<void> _until(bool Function() done) async {
  final guard = Stopwatch()..start();
  while (!done()) {
    if (guard.elapsed > const Duration(seconds: 10)) {
      throw StateError('no frame arrived');
    }
    await Future<void>.delayed(const Duration(milliseconds: 1));
  }
}

/// Every path under `~/.nocterm`, or null when it does not exist.
List<String>? _noctermFiles() {
  final home =
      Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'];
  if (home == null) return null;
  final dir = Directory('$home${Platform.pathSeparator}.nocterm');
  if (!dir.existsSync()) return null;
  return [for (final e in dir.listSync(recursive: true)) e.path]..sort();
}

/// Loopback TCP listeners this process holds that are not in [before].
Future<bool> _ownsNewListener(Set<String> before) async =>
    (await _listeners()).difference(before).isNotEmpty;

Future<Set<String>> _listeners() async {
  final ProcessResult r;
  if (Platform.isWindows) {
    r = await Process.run('netstat', ['-ano', '-p', 'TCP']);
    return {
      for (final line in '${r.stdout}'.split('\n'))
        if (line.contains('LISTENING') && line.trim().endsWith(' $pid'))
          line.trim(),
    };
  }
  r = await Process.run('ss', ['-ltnpH']);
  return {
    for (final line in '${r.stdout}'.split('\n'))
      if (line.contains('pid=$pid,')) line.trim(),
  };
}

void main() {
  test('binding starts without runApp and draws the stub transcript', () async {
    final before = _noctermFiles();
    final listening = await _listeners();
    final (drawn, inert, ownsListener) = await Isolate.run(() async {
      final screen = _Screen();
      final session = await TerminalSession.start(screen.backend);
      final drawn = screen.out.toString();
      // Ctrl+G is inert: no debug overlay, nothing redrawn.
      final length = screen.out.length;
      session.handle(const KeyEvent(Key.char, char: 'g', ctrl: true));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final inert = screen.out.length == length;
      final ownsListener = await _ownsNewListener(listening);
      await session.stop();
      return (drawn, inert, ownsListener);
    });
    expect(drawn, contains(_enterAlt));
    expect(drawn, contains('kehai'));
    expect(drawn, isNot(contains(windowTooSmall)));
    expect(inert, isTrue);
    expect(ownsListener, isFalse, reason: 'no listening socket');
    expect(_noctermFiles(), before, reason: 'nothing written under ~/.nocterm');
  });

  test('minimum-window warning follows resizes', () async {
    final (small, restored) = await Isolate.run(() async {
      final screen = _Screen();
      final session = await TerminalSession.start(screen.backend);
      final start = screen.out.length;
      screen.size = const Size(50, 10);
      session.handle(const ResizeEvent(50, 10));
      await _until(() => screen.out.toString().contains(windowTooSmall));
      final small = screen.out.toString().substring(start);
      final mark = screen.out.length;
      screen.size = const Size(80, 24);
      session.handle(const ResizeEvent(80, 24));
      await _until(
        () => screen.out.toString().substring(mark).contains('kehai'),
      );
      await session.stop();
      return (small, true);
    });
    expect(small, contains(windowTooSmall));
    expect(restored, isTrue);
  });

  test('terminal restored after normal exit', () async {
    final (tail, restored, again) = await Isolate.run(() async {
      final screen = _Screen();
      var restored = 0;
      final session = await TerminalSession.start(
        screen.backend,
        restoreInput: () => restored++,
      );
      await session.stop();
      final once = restored;
      await session.stop();
      return (screen.out.toString().split(_enterAlt).last, once, restored);
    });
    expect(tail, contains(_leaveAlt));
    expect(tail, contains(_showCursor));
    expect(restored, 1);
    expect(again, 1, reason: 'stop is idempotent');
  });

  test('terminal restored after a forced uncaught error', () async {
    final (tail, restored, error) = await Isolate.run(() async {
      final screen = _Screen();
      var restored = 0;
      Object? error;
      try {
        await TerminalSession.run(
          screen.backend,
          restoreInput: () => restored++,
          (session) async {
            // An error no caller handles.
            Timer.run(() => throw StateError('forced'));
            await Completer<void>().future;
          },
        );
      } on StateError catch (e) {
        error = '$e';
      }
      return (screen.out.toString().split(_enterAlt).last, restored, error);
    });
    expect(error, contains('forced'));
    expect(tail, contains(_leaveAlt));
    expect(tail, contains(_showCursor));
    expect(restored, 1);
  });
}
