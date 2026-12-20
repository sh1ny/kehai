import 'package:test/test.dart';

import '../support/fake_provider.dart';
import '../support/rpc_support.dart';
import '../support/steering_support.dart';

// engine-rpc → Steer replies.
void main() {
  test('Known id after its exchange ended', () async {
    final tool = GatedTool();
    final rig = await rpcRig(
      FakeProvider.steps([callStep('c1'), textOnly('done')]),
      tools: {'read': tool},
    );
    await rig.nextOfType('snapshot');
    submitOver(rig, 'r1');
    await tool.started.future;
    final exchange = exchangeOf(rig.writer, 'r1');
    steerOver(rig, 's1', 'use the fake clock', exchange: exchange);
    await rig.answerTo('s1');
    tool.gate.complete();
    await rig.requestSettled('r1');
    final from = rig.events.length;

    steerOver(rig, 's1', 'use the fake clock', exchange: exchange);

    expect(await rig.answerTo('s1', from: from), {
      'type': 'reply',
      'to': 's1',
      'ok': true,
      'state': 'completed',
      'outcome': {'step': 's-00000002'},
    });
  });
}
