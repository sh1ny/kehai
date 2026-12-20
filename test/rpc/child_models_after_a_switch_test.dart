import 'dart:convert';

import 'package:kehai/kehai.dart';
import 'package:test/test.dart';

import '../support/fake_provider.dart';
import '../support/rpc_support.dart';
import '../support/selection_support.dart';
import '../support/session_support.dart';

String _agent(String role) => jsonEncode({'role': role, 'prompt': 'go'});

void main() {
  test('Three roles after a switch', () async {
    final ws = await tempDir();
    writeRole(ws, 'worker');
    writeRole(ws, 'reviewer', model: 'reviewer');
    writeRole(ws, 'scout', model: 'scout');
    final launches = ChildLaunches();
    final rig = await rpcRig(
      FakeProvider.steps([
        [
          callOf('a1', 'agent', _agent('worker')),
          callOf('a2', 'agent', _agent('reviewer')),
          callOf('a3', 'agent', _agent('scout')),
          toolUse,
        ],
        textOnly('done'),
      ]),
      tools: {'agent': launches.tool},
      workspace: ws,
      model: 'm1',
      effort: 'medium',
      models: const [
        ModelInfo(id: 'm1', name: 'm1'),
        ModelInfo(id: 'm2', name: 'm2'),
        ModelInfo(id: 'm3', name: 'm3'),
      ],
      config: const UserConfig(agentModels: {'reviewer': 'm3'}),
    );
    final snapshot = await rig.nextOfType('snapshot');
    rig.send({'type': 'select', 'model': 'm2'});
    expect((await rig.answerTo('select'))['type'], 'reply');
    rig.send({
      'type': 'submit',
      'id': 'r1',
      'text': 'launch',
      'turn': snapshot['turn'],
    });
    await rig.requestSettled('r1');

    final byRole = {
      for (final args in launches.argv) args[args.indexOf('--role') + 1]: args,
    };
    String? flag(String role, String name) {
      final args = byRole[role]!;
      return args[args.indexOf(name) + 1];
    }

    expect(flag('worker', '--model'), 'm2');
    expect(flag('reviewer', '--model'), 'm3');
    // The unmapped alias falls back to the parent model; its note names
    // that same model once the child reports its identity.
    expect(flag('scout', '--model'), 'm2');
    for (final role in ['worker', 'reviewer', 'scout']) {
      expect(flag(role, '--effort'), 'medium', reason: role);
    }
  });
}
