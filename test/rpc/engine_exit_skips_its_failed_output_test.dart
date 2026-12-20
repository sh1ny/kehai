import 'dart:convert';
import 'dart:io';

import 'package:kehai/kehai.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/engine_exit_support.dart';
import '../support/fake_openai.dart';
import '../support/gated_sink.dart';
import '../support/login_support.dart';

// engine-rpc → Engine exit skips its failed output.
void main() {
  late TestHome home;
  late Directory workspace;

  setUp(() {
    home = TestHome();
    workspace = Directory.systemTemp.createTempSync('kehai_ws_');
    addTearDown(() {
      if (workspace.existsSync()) workspace.deleteSync(recursive: true);
    });
  });

  Future<InProcessEngine> started() async {
    final fake = await FakeOpenAi.start();
    home.store.replace(loggedInRecord());
    File(p.join(home.path, 'config.json'))
        .writeAsStringSync(jsonEncode({'model': 'gpt-fake'}));
    final engine = startInProcess(
      const [],
      home: home,
      workspace: workspace,
      fake: fake,
    );
    await engine.lineWhere((l) => l['type'] == 'snapshot');
    return engine;
  }

  test('Final RPC flush fails after input EOF', () async {
    final engine = await started();
    final held = engine.stdout.holdNext();
    engine.send({'type': 'status', 'id': 'q1'});
    await held.reached;
    await engine.stdin.close();

    held.fail();

    expect(await engine.exitCode(), 1);
    final lock = await SessionWriter.open(engine.sessionDir(home));
    await lock.close();
    expect(
      engine.stdoutFlushesAtExit,
      engine.stdout.started,
      reason: 'no flush of standard output after it failed',
    );
    expect(engine.stderr.started, 1, reason: 'standard error is flushed');
  });

  test('Startup failure output fails', () async {
    // Not logged in: startup fails before the server runs.
    late HeldFlush held;
    final engine = startInProcess(
      const [],
      home: home,
      workspace: workspace,
      beforeStart: (engine) => held = engine.stdout.holdNext(),
    );
    await held.reached;

    held.fail();

    expect(await engine.exitCode(), isNot(0));
    expect(engine.stdoutFlushesAtExit, 1, reason: 'only the failed one');
    expect(engine.stderr.started, 1);
  });

  test('Clean RPC exit keeps its final flush', () async {
    final engine = await started();
    final flushes = engine.stdout.started;
    await engine.stdin.close();

    expect(await engine.exitCode(), 0);
    expect(engine.stdoutFlushesAtExit, greaterThan(flushes));
    expect(engine.stderr.started, 1);
    expect(engine.stdout.failed, isFalse);
  });
}
