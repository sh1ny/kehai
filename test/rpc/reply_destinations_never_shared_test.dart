import 'package:test/test.dart';

import '../support/fake_provider.dart';
import '../support/rpc_support.dart';
import '../support/steering_support.dart';

// engine-rpc → Reply destinations never shared. The client holds the second
// operation until the interrupt's reply; these check the engine side of that
// order: each operation then gets exactly one reply addressed to `interrupt`.
void main() {
  test('Steer named after an outstanding interrupt', () async {
    final tool = GatedTool();
    final rig = await rpcRig(
      FakeProvider.steps([callStep('c1'), textOnly('done')]),
      tools: {'read': tool},
    );
    await rig.nextOfType('snapshot');
    submitOver(rig, 'r1');
    await tool.started.future;
    final exchange = exchangeOf(rig.writer, 'r1');

    rig.send({'type': 'interrupt'});
    tool.gate.complete();
    final interrupt = await rig.answerTo('interrupt');
    expect(interrupt, {
      'type': 'reply',
      'to': 'interrupt',
      'ok': true,
      'running': true,
    });
    await rig.requestSettled('r1');
    final seen = rig.events.length;

    steerOver(rig, 'interrupt', 'also this', exchange: exchange);

    final refusal = await rig.answerTo('interrupt', from: seen);
    expect(refusal['type'], 'error');
    await pumpEventQueue();
    expect(answersAfter(rig, 'interrupt', seen), [refusal]);
    expect(answersTo(rig, 'interrupt').first, interrupt);
  });

  test('Status of a recorded request named interrupt', () async {
    final rig = await rpcRig(FakeProvider.steps([textOnly('done')]));
    await rig.nextOfType('snapshot');
    // An older client named a submit `interrupt`.
    submitOver(rig, 'interrupt');
    await rig.requestSettled('interrupt');
    final recorded = requestOf(rig.writer, 'interrupt');
    expect(recorded, containsPair('state', 'completed'));

    var seen = rig.events.length;
    rig.send({'type': 'interrupt'});
    expect(await rig.answerTo('interrupt', from: seen), {
      'type': 'reply',
      'to': 'interrupt',
      'ok': true,
      'running': false,
    });
    seen = rig.events.length;
    rig.send({'type': 'status', 'id': 'interrupt'});

    final status = await rig.answerTo('interrupt', from: seen);
    expect(status['state'], 'completed');
    await pumpEventQueue();
    expect(answersAfter(rig, 'interrupt', seen), [status]);
    expect(requestOf(rig.writer, 'interrupt'), recorded);
  });
}

/// Every `reply` or `error` addressed to [to] from event [from] on.
List<Map<String, Object?>> answersAfter(RpcRig rig, String to, int from) => [
  for (final e in rig.events.skip(from))
    if ((e['type'] == 'reply' || e['type'] == 'error') && e['to'] == to) e,
];

/// Every `reply` or `error` addressed to [to].
List<Map<String, Object?>> answersTo(RpcRig rig, String to) =>
    answersAfter(rig, to, 0);
