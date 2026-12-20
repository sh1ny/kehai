import 'dart:convert';
import 'dart:io';

import 'package:kehai/kehai.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/engine_exit_support.dart';
import '../support/fake_openai.dart';
import '../support/login_support.dart';

/// Whether [line] is an update setting [path] to a map whose `status` or
/// `state` is [value].
bool _updates(Map<String, Object?> line, String path, String value) {
  if (line['type'] != 'update') return false;
  final record = line['record']! as Map<String, Object?>;
  final node = record['value'];
  return record['path'] == path &&
      node is Map<String, Object?> &&
      (node['status'] == value || node['state'] == value);
}

// engine-rpc → Signals and client loss.
void main() {
  late TestHome home;
  late Directory workspace;
  late FakeOpenAi fake;

  setUp(() async {
    home = TestHome();
    workspace = Directory.systemTemp.createTempSync('kehai_ws_');
    addTearDown(() {
      if (workspace.existsSync()) workspace.deleteSync(recursive: true);
    });
    fake = await FakeOpenAi.start();
    home.store.replace(loggedInRecord());
    File(p.join(home.path, 'config.json'))
        .writeAsStringSync(jsonEncode({'model': 'gpt-fake'}));
  });

  test('Client exits mid-exchange', () async {
    fake.responsesScripts.add(
      ResponsesScript.sse([
        SseEvent.json('response.created', {
          'response': {'id': 'resp_1'},
        }),
        SseEvent.json('response.output_item.done', {
          'item': {
            'type': 'function_call',
            'call_id': 'call_sleep',
            'name': 'bash',
            'arguments': jsonEncode({'command': 'sleep 120'}),
          },
        }),
        SseEvent.json('response.completed', {
          'response': {'id': 'resp_1'},
        }),
      ]),
    );
    final engine = startInProcess(
      const [],
      home: home,
      workspace: workspace,
      fake: fake,
    );
    await engine.lineWhere((l) => l['type'] == 'snapshot');
    engine.send({'type': 'submit', 'id': 'r1', 'text': 'wait', 'turn': 0});
    final prompt = await engine.lineWhere((l) => l['type'] == 'prompt');
    final item = prompt['item']! as Map<String, Object?>;
    engine.send({'type': 'answer', 'key': item['key'], 'text': 'allow'});
    final key = callKey('call_sleep');
    await engine.lineWhere((l) => _updates(l, 'body/calls/$key', 'running'));

    await engine.stdin.close();

    expect(await engine.exitCode(), 0);
    final reopened = await SessionWriter.open(engine.sessionDir(home));
    addTearDown(reopened.close);
    expect(
      reopened.tree.get(SessionPath.parse('body/calls/$key')),
      allOf(
        containsPair('status', 'cancelled'),
        containsPair('reason', 'shutdown'),
      ),
    );
    expect(
      reopened.tree.get(SessionPath.parse('body/exchanges/x-00000001')),
      containsPair('state', 'cancelled'),
    );
  });

  test('Output failure after input EOF', () async {
    final engine = startInProcess(
      const [],
      home: home,
      workspace: workspace,
      fake: fake,
    );
    await engine.lineWhere((l) => l['type'] == 'snapshot');
    final held = engine.stdout.holdNext();
    engine.send({'type': 'status', 'id': 'q1'});
    await held.reached;
    await engine.stdin.close();
    await pumpEventQueue();

    held.fail();

    expect(await engine.exitCode(), 1);
    final reopened = await SessionWriter.open(engine.sessionDir(home));
    await reopened.close();
    expect(engine.stdout.started, engine.stdoutFlushesAtExit);
    expect(engine.stdout.flushes, lessThan(engine.stdout.started));
  });
}
