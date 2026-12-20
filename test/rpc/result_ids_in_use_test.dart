import 'package:test/test.dart';

import '../support/fake_provider.dart';
import '../support/gated_sink.dart';
import '../support/result_read_support.dart';
import '../support/rpc_support.dart';
import '../support/steering_support.dart';

/// The refusal of a `result` whose id is in use, as sent.
Map<String, Object?> _inUse(String id) => {
  'type': 'error',
  'to': 'result',
  'message': 'result id $id in use',
};

// engine-rpc → Result ids in use.
void main() {
  test('Fixed destination as a result id', () async {
    final opener = TestOpener();
    final rig = await rpcRig(
      FakeProvider.steps(const []),
      openResult: opener.call,
    );
    await rig.nextOfType('snapshot');
    final handle = await seedLines(rig, ['one']);
    // An answer is open: its key is unknown, so its refusal is its reply.
    rig.send({'type': 'answer', 'key': 'k-none', 'text': 'allow'});
    sendRead(rig, 'answer', handle);

    expect(await rig.answerTo('result'), _inUse('answer'));
    final answer = await rig.answerTo('answer');
    expect(answersTo(rig, 'answer'), [answer]);
    expect(answer['message'], isNot(contains('result')));
    expect(opener.opened, isEmpty);
  });

  test('Result id equal to a running submit', () async {
    final tool = GatedTool();
    final opener = TestOpener();
    final rig = await rpcRig(
      FakeProvider.steps([callStep('c1'), textOnly('done')]),
      tools: {'read': tool},
      openResult: opener.call,
    );
    await rig.nextOfType('snapshot');
    final handle = await seedLines(rig, ['one']);
    submitOver(rig, 'p1');
    await tool.started.future;
    final before = requestOf(rig.writer, 'p1');
    final replies = answersTo(rig, 'p1');

    sendRead(rig, 'p1', handle);

    expect(await rig.answerTo('result'), _inUse('p1'));
    expect(answersTo(rig, 'p1'), replies, reason: "p1's replies unchanged");
    expect(requestOf(rig.writer, 'p1'), before);
    expect(opener.opened, isEmpty);
    tool.gate.complete();
    await rig.requestSettled('p1');
    expect(requestOf(rig.writer, 'p1'), containsPair('state', 'completed'));
  });

  test('Id reused while a read runs', () async {
    final opener = TestOpener((inner, _) => TestChunks(inner, gated: true));
    final rig = await rpcRig(
      FakeProvider.steps(const []),
      openResult: opener.call,
    );
    await rig.nextOfType('snapshot');
    final handle = await seedLines(rig, ['one']);
    sendRead(rig, 'p1', handle);
    await until(() => opener.opened.isNotEmpty);
    await opener.opened.single.waiting;

    sendRead(rig, 'p1', handle);
    expect(await rig.answerTo('result'), _inUse('p1'));
    opener.opened.single.open();
    final reply = await rig.answerTo('p1');

    expect(reply['type'], 'reply');
    expect(reply['lines'], ['one']);
    expect(answersTo(rig, 'result'), hasLength(1));
    expect(answersTo(rig, 'p1'), hasLength(1));
    expect(opener.opened, hasLength(1));
  });
}
