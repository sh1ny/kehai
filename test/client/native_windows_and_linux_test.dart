/// line-client → Native Windows and Linux.
@Timeout(Duration(minutes: 3))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:kehai/src/cli/cli.dart' as command;
import 'package:test/test.dart';

import '../support/client_process_support.dart';
import '../support/fake_openai.dart';
import '../support/login_support.dart';

void main() {
  test('Windows console', () async {
    final home = TestHome();
    final workspace = testWorkspace();
    final fake = await FakeOpenAi.start();
    home.store.replace(loggedInRecord());
    final turn = sseTextTurn('par');
    fake.responsesScripts.add(
      ResponsesScript.sse([
        turn[0],
        turn[1],
        const Delay(Duration(seconds: 60)),
      ]),
    );
    final input = StreamController<String>();
    final interrupts = StreamController<Object?>();
    final out = TestSink();
    addTearDown(() {
      if (!input.isClosed) unawaited(input.close());
      unawaited(interrupts.close());
    });

    // `--line` at a console: standard input is a terminal.
    final exit = command.runCli(
      const ['--line', '--model', 'gpt-fake'],
      environment: {'KEHAI_HOME': home.path},
      out: out,
      err: TestSink(),
      stdinIsTerminal: true,
      interrupts: interrupts.stream,
      clientInput: input.stream,
      engineStarter: (args) =>
          startChildEngine(args, home: home, workspace: workspace, fake: fake),
    );
    await out.until((text) => text.endsWith('> '));

    input.add('naïve');
    await out.until((text) => text.endsWith('par'));
    expect(fake.responsesRequests, hasLength(1));
    expect(jsonEncode(fake.responsesRequests.single.json), contains('naïve'));

    interrupts
      ..add(null)
      ..add(null);
    await out.until(
      (text) => text.contains('interrupting…') && text.endsWith('> '),
    );
    expect(out.lines.where((l) => l == 'interrupting…'), hasLength(1));

    unawaited(input.close());
    expect(await exit.timeout(const Duration(seconds: 30)), 0);
  }, skip: Platform.isWindows ? false : 'Windows only');
}
