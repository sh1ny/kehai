/// line-client → Client over the engine process.
@Timeout(Duration(minutes: 3))
library;

import 'dart:async';
import 'dart:io';

import 'package:kehai/src/cli/cli.dart' as command;
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/client_process_support.dart';
import '../support/fake_openai.dart';
import '../support/login_support.dart';

void main() {
  late TestHome home;
  late Directory workspace;

  setUp(() {
    home = TestHome();
    workspace = testWorkspace();
  });

  test('Start', () async {
    // The engine is started as `kehai rpc` with the model option and
    // without `--line`, also when standard input is a terminal.
    List<String>? engineArgs;
    final code = await command.runCli(
      const ['--line', '--model', 'gpt-5.5'],
      environment: {'KEHAI_HOME': home.path},
      out: StringBuffer(),
      err: StringBuffer(),
      stdinIsTerminal: true,
      interrupts: const Stream<Object?>.empty(),
      clientInput: const Stream<String>.empty(),
      engineStarter: (args) async {
        engineArgs = List.of(args);
        throw const ProcessException('test engine', [], 'captured');
      },
    );
    expect(code, 1, reason: 'the captured start fails on purpose');
    expect(engineArgs, ['--model', 'gpt-5.5']);

    final fake = await FakeOpenAi.start();
    home.store.replace(loggedInRecord());
    final client = await startClient(
      const ['--line', '--model', 'gpt-fake'],
      home: home,
      workspace: workspace,
      fake: fake,
    );
    await client.untilOut((text) => text.endsWith('> '));

    final header = RegExp(r'session (\S+) +model gpt-fake')
        .firstMatch(client.stdoutText);
    expect(header, isNotNull, reason: client.stdoutText);
    final sessions = Directory(p.join(home.path, 'sessions'))
        .listSync(recursive: true)
        .whereType<Directory>();
    expect(sessions.any((d) => p.basename(d.path) == header!.group(1)), isTrue);

    await client.process.stdin.close();
    expect(await client.exitCode(), 0);
  });

  test('Engine cannot start', () async {
    final client = await startClient(
      const ['--line', '--model', 'gpt-fake'],
      home: home,
      workspace: workspace,
    );

    expect(await client.exitCode(), 1);
    expect(client.stderrText, contains('kehai login openai'));
  });

  test('Piped input selects the line client', () async {
    final fake = await FakeOpenAi.start();
    home.store.replace(loggedInRecord());
    fake.responsesScripts.add(ResponsesScript.sse(sseTextTurn('piped reply')));

    final client = await startClient(
      const ['--model', 'gpt-fake'],
      home: home,
      workspace: workspace,
      fake: fake,
    );
    client.process.stdin.write('hello\n');
    await client.process.stdin.close();

    expect(await client.exitCode(), 0);
    expect(client.stdoutText, contains('piped reply'));
    expect(fake.responsesRequests, hasLength(1));
  });
}
