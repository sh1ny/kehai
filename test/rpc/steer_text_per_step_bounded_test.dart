import 'package:test/test.dart';

import '../support/fake_provider.dart';
import '../support/rpc_support.dart';
import '../support/steering_support.dart';

// engine-rpc → Steer text per step bounded.
void main() {
  final big = 'y' * (300 * 1024);

  test('Two large steers', () async {
    final tool = GatedTool();
    final rig = await rpcRig(
      FakeProvider.steps([callStep('c1'), textOnly('done')]),
      tools: {'read': tool},
    );
    await rig.nextOfType('snapshot');
    submitOver(rig, 'r1');
    await tool.started.future;
    final exchange = exchangeOf(rig.writer, 'r1');
    steerOver(rig, 's1', big, exchange: exchange);
    expect(await rig.answerTo('s1'), containsPair('state', 'admitted'));

    steerOver(rig, 's2', big, exchange: exchange);

    final refused = await rig.answerTo('s2');
    expect(refused['type'], 'error');
    expect(refused['message'], 'steers too large for one step (limit 512 KiB)');
    expect(requestOf(rig.writer, 's2'), isNull);
    tool.gate.complete();
    await rig.requestSettled('r1');
  });

  test('Attachment releases the steer byte allowance', () async {
    final tool = RunGates();
    final rig = await rpcRig(
      FakeProvider.steps([callStep('c1'), callStep('c2'), textOnly('done')]),
      tools: {'read': tool},
    );
    await rig.nextOfType('snapshot');
    submitOver(rig, 'r1');
    await tool.started(0);
    final exchange = exchangeOf(rig.writer, 'r1');
    steerOver(rig, 's1', big, exchange: exchange);
    expect(await rig.answerTo('s1'), containsPair('state', 'admitted'));
    tool.release(0);
    // Step 2 attached s1 and its call c2 holds the exchange open.
    await tool.started(1);
    expect(requestOf(rig.writer, 's1'), containsPair('state', 'completed'));

    steerOver(rig, 's2', big, exchange: exchange);

    expect(await rig.answerTo('s2'), {
      'type': 'reply',
      'to': 's2',
      'ok': true,
      'state': 'admitted',
    });
    tool.release(1);
    await rig.requestSettled('r1');
    expect(requestOf(rig.writer, 's2')!['outcome'], {'step': 's-00000003'});
  });
}
