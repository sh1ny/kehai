/// terminal-client → Fullscreen client start.
@Timeout(Duration(minutes: 3))
library;

import 'dart:async';
import 'dart:isolate';

import 'package:kehai/src/cli/cli.dart' as command;
import 'package:kehai/src/tui/app/fullscreen_client.dart';
import 'package:kehai/src/tui/input/events.dart';
import 'package:kehai/src/tui/view/dock_layout.dart';
import 'package:test/test.dart';

import '../../support/client_process_support.dart';
import '../../support/login_support.dart';
import 'client_support.dart';

// nocterm registers VM service extensions once per isolate; each session
// runs in a fresh isolate.

void main() {
  test('Terminal start', () async {
    // Standard input and output are terminals and `--line` is absent: the
    // fullscreen client runs, with the engine options.
    List<String>? captured;
    final code = await command.runCli(
      const ['--model', 'gpt-6.1-sol'],
      environment: const {},
      out: StringBuffer(),
      err: StringBuffer(),
      stdinIsTerminal: true,
      stdoutIsTerminal: true,
      interrupts: const Stream<Object?>.empty(),
      clientInput: const Stream<String>.empty(),
      fullscreenRunner:
          ({
            required engineArgs,
            required starter,
            required err,
            required environment,
          }) async {
            captured = List.of(engineArgs);
            return 0;
          },
    );
    expect(code, 0);
    expect(captured, ['--model', 'gpt-6.1-sol']);

    // The client opens the alternate screen with an empty transcript, the
    // composer focused and the model in the status line.
    final (output, rows, exit) = await Isolate.run(() async {
      final terminal = RecordingTerminal();
      final engine = FakeEngine();
      final input = StreamController<InputEvent>();
      final frames = <ScreenFrame>[];
      final done = runFullscreenClient(
        engine: engine,
        input: input.stream,
        backend: terminal.backend,
        err: StringBuffer(),
        onWritten: frames.add,
      );
      engine
        ..emit({'type': 'hello', 'session': 's-1', 'model': 'gpt-6.1-sol'})
        ..emit({
          'type': 'snapshot',
          'offset': 0,
          'turn': 0,
          'tree': <String, Object?>{},
        });
      await until(
        () => frames.any((f) => f.texts(RowKind.status).first.contains('sol')),
      );
      final shown = frames.last;
      final rows = [for (final r in shown.rows) '${r.kind.name}|${r.text}'];
      final output = terminal.out.toString();
      // `/quit` ends the client.
      for (final c in '/quit'.split('')) {
        input.add(KeyEvent(Key.char, char: c));
      }
      input.add(const KeyEvent(Key.enter));
      final exit = await done;
      return (output, rows, exit);
    });
    expect(output, contains(enterAlt));
    expect(exit, 0);
    expect(
      rows.where((r) => r.startsWith('transcript|')),
      everyElement('transcript|'),
    );
    expect(rows.where((r) => r.startsWith('prompt')), isEmpty);
    expect(rows[rows.length - 2], 'composer|> ');
    expect(rows.last, startsWith('status|'));
    expect(rows.last, contains('gpt-6.1-sol'));
  });

  test('Output redirected', () async {
    final home = TestHome();
    final workspace = testWorkspace();
    final client = await startClient(
      const [],
      home: home,
      workspace: workspace,
    );
    await client.process.stdin.close();
    await client.exitCode();
    expect(client.stdoutText, isNot(contains(enterAlt)));
    expect(client.stderrText, isNot(contains(enterAlt)));
  });

  test('Engine fails at start', () async {
    final (output, err, exit) = await Isolate.run(() async {
      final terminal = RecordingTerminal();
      final engine = FakeEngine();
      final err = StringBuffer();
      final done = runFullscreenClient(
        engine: engine,
        input: const Stream<InputEvent>.empty(),
        backend: terminal.backend,
        err: err,
      );
      engine
        ..emit({'type': 'fatal', 'message': 'not logged in'})
        ..end(1);
      final exit = await done;
      return (terminal.out.toString(), err.toString(), exit);
    });
    expect(exit, 1);
    expect(err, 'not logged in\n');
    final entered = output.indexOf(enterAlt);
    expect(entered, greaterThanOrEqualTo(0));
    expect(output.indexOf(leaveAlt, entered), greaterThan(entered));
  });
}
