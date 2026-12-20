import 'package:kehai/kehai.dart';
import 'package:test/test.dart';

import '../support/fake_provider.dart';
import '../support/rpc_support.dart';
import '../support/selection_support.dart';

const _models = [
  ModelInfo(id: 'gpt-6.1-sol', name: 'sol'),
  ModelInfo(id: 'gpt-6.3-astra', name: 'astra'),
];

/// A rig whose exchange sends [select] from inside its first tool call and
/// keeps the answer.
Future<(RpcRig, Map<String, Object?> Function())> _rig(
  Map<String, Object?> select,
  List<List<ProviderEvent>> after,
) async {
  late RpcRig rig;
  Map<String, Object?>? answer;
  rig = await rpcRig(
    FakeProvider.steps([
      [callOf('c1', 'read', '{"path":"a.txt"}'), toolUse],
      ...after,
    ]),
    model: 'gpt-6.1-sol',
    models: _models,
    effort: 'medium',
    tools: {
      'read': HookTool((_) async {
        final from = rig.events.length;
        rig.send({'type': 'select', ...select});
        answer = await rig.answerTo('select', from: from);
      }),
    },
  );
  await rig.nextOfType('snapshot');
  return (rig, () => answer!);
}

void _submit(RpcRig rig, String id) => rig.send({
  'type': 'submit',
  'id': id,
  'text': 'go $id',
  'turn': rig.writer.currentTurn,
});

List<Object?> _stepField(RpcRig rig, String field) => [
  for (final step
      in (rig.writer.tree.get(SessionPath.parse('body/steps'))! as Map).values)
    (step as Map)[field],
];

void main() {
  test('Model switch while a turn runs', () async {
    final (rig, answer) = await _rig(
      {'model': 'gpt-6.3-astra'},
      [textOnly('done')],
    );
    _submit(rig, 'r1');
    await rig.requestSettled('r1');

    expect(answer()['type'], 'error');
    expect(answer()['message'], 'cannot switch model while a turn runs');
    expect(rig.driver.selection.selection, 0);
    expect(rig.driver.selection.model, 'gpt-6.1-sol');
  });

  test('Effort while a turn runs', () async {
    final (rig, answer) = await _rig(
      {'effort': 'high'},
      [textOnly('done'), textOnly('next')],
    );
    _submit(rig, 'r1');
    await rig.requestSettled('r1');
    expect(answer()['type'], 'reply');
    expect(answer()['effort'], 'high');

    _submit(rig, 'r2');
    await rig.requestSettled('r2');
    expect(_stepField(rig, 'effort'), ['medium', 'medium', 'high']);
  });
}
