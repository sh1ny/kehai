import 'package:kehai/kehai.dart';
import 'package:test/test.dart';

import '../support/fake_provider.dart';
import '../support/rpc_support.dart';
import '../support/selection_support.dart';

void main() {
  test('Select while idle', () async {
    final rig = await rpcRig(
      FakeProvider.steps([textOnly('one')]),
      effort: 'medium',
    );
    final snapshot = await rig.nextOfType('snapshot');
    rig.send({'type': 'select', 'effort': 'high'});
    final reply = await rig.answerTo('select');
    expect(reply['type'], 'reply');
    expect(reply['effort'], 'high');

    rig.send({
      'type': 'submit',
      'id': 'r1',
      'text': 'go',
      'turn': snapshot['turn'],
    });
    await rig.requestSettled('r1');
    final step =
        rig.writer.tree.get(SessionPath.parse('body/steps/s-00000001'))! as Map;
    expect(step['effort'], 'high');
  });

  test('Unknown model', () async {
    final rig = await rpcRig(
      FakeProvider.steps(const []),
      model: 'gpt-6.1-sol',
      models: const [ModelInfo(id: 'gpt-6.1-sol', name: 'sol')],
    );
    await rig.nextOfType('snapshot');
    rig.send({'type': 'select', 'model': 'gpt-0'});
    final answer = await rig.answerTo('select');

    expect(answer['type'], 'error');
    expect(answer['message'], 'model gpt-0 is not available');
    expect(rig.driver.selection.selection, 0);
    expect(rig.driver.selection.model, 'gpt-6.1-sol');
  });
}
