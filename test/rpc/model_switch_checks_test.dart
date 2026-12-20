import 'package:kehai/kehai.dart';
import 'package:test/test.dart';

import '../support/fake_provider.dart';
import '../support/rpc_support.dart';
import '../support/selection_support.dart';

const _models = [
  ModelInfo(id: 'gpt-6.1-sol', name: 'sol', contextWindow: 400000),
  ModelInfo(id: 'gpt-6.3-astra', name: 'astra', contextWindow: 272000),
];

void _submit(RpcRig rig, String id) => rig.send({
  'type': 'submit',
  'id': id,
  'text': 'go $id',
  'turn': rig.writer.currentTurn,
});

void main() {
  test('Select a model', () async {
    final rig = await rpcRig(
      FakeProvider.steps([textOnly('one')]),
      model: 'gpt-6.1-sol',
      models: _models,
    );
    await rig.nextOfType('snapshot');
    rig.send({'type': 'select', 'model': 'gpt-6.3-astra'});
    final reply = await rig.answerTo('select');

    expect(reply['type'], 'reply');
    expect(reply['model'], 'gpt-6.3-astra');
    expect(reply['selection'], 1);
    expect(reply['offset'], rig.writer.committedLength);
    final status = reply['compaction']! as Map<String, Object?>;
    expect(status['model'], 'gpt-6.3-astra');
    expect(status['backendWindow'], 272000);
    expect(status['window'], 272000);

    _submit(rig, 'r1');
    await rig.requestSettled('r1');
    final step =
        rig.writer.tree.get(SessionPath.parse('body/steps/s-00000001'))! as Map;
    expect(step['model'], 'gpt-6.3-astra');
    // The reply carried the status: none was sent apart from it before the
    // exchange began.
    final replyAt = rig.events.indexOf(reply);
    final firstUpdate = rig.events.indexWhere(
      (e) => e['type'] == 'update',
      replyAt,
    );
    expect(
      rig.events
          .sublist(replyAt, firstUpdate)
          .where((e) => e['type'] == 'compaction_status'),
      isEmpty,
    );
  });

  test('Compacted under another model', () async {
    final rig = await rpcRig(
      FakeProvider.steps([textOnly('one')]),
      model: 'gpt-6.1-sol',
      models: _models,
    );
    final snapshot = await rig.nextOfType('snapshot');
    rig.send({
      'type': 'submit',
      'id': 'r1',
      'text': 'go',
      'turn': snapshot['turn'],
    });
    await rig.requestSettled('r1');
    await seedBoundary(
      rig.writer,
      rig.writer.currentTurn + 1,
      exchange: 1,
      model: 'gpt-6.1-sol',
      lineage: recordedLineage(rig.writer, 1),
    );

    final from = rig.events.length;
    rig.send({'type': 'select', 'model': 'gpt-6.3-astra'});
    final answer = await rig.answerTo('select', from: from);
    expect(answer['type'], 'error');
    expect(
      answer['message'],
      'cannot switch model: history is compacted under gpt-6.1-sol; '
      'start a new session',
    );
    expect(rig.driver.selection.selection, 0);
    expect(rig.driver.selection.model, 'gpt-6.1-sol');
  });
}
