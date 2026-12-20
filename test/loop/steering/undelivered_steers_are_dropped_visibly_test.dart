import 'package:kehai/kehai.dart';
import 'package:test/test.dart';

import '../../support/fake_provider.dart';
import '../../support/rpc_support.dart';
import '../../support/steering_support.dart';

// turn-steering → Undelivered steers are dropped visibly.
void main() {
  test('Interrupt before delivery', () async {
    final tool = GatedTool();
    final rig = await rpcRig(
      FakeProvider.steps([callStep('c1'), textOnly('never')]),
      tools: {'read': tool},
    );
    await rig.nextOfType('snapshot');
    submitOver(rig, 'r1');
    await tool.started.future;
    steerOver(rig, 's4', 'queued', exchange: exchangeOf(rig.writer, 'r1'));
    expect(await rig.answerTo('s4'), containsPair('state', 'admitted'));
    rig.send({'type': 'interrupt'});
    await rig.requestSettled('r1');
    final from = rig.events.length;

    rig.send({'type': 'status', 'id': 's4'});

    expect(await rig.answerTo('s4', from: from), {
      'type': 'reply',
      'to': 's4',
      'ok': true,
      'state': 'failed',
      'reason': 'dropped: cancelled',
    });
  });

  test('Interrupt while step-limit drops are written', () async {
    final tool = GatedTool()..gate.complete();
    final rig = await SteerRig.create(
      [
        for (var i = 0; i < maxSteps; i++) callStep('c$i'),
        textOnly('never sent'),
      ],
      tools: {'read': tool},
    );
    addTearDown(rig.close);
    rig.provider.hold(maxSteps - 1);
    await rig.start('r1', 'go');
    await rig.provider.reached(maxSteps - 1);
    await rig.steer('s1', 'one');
    await rig.steer('s2', 'two');
    final held = rig.holds.holdWhen(
      (l) => l.contains('"meta/requests/s1"') && l.contains('step limit'),
    );
    rig.provider.release(maxSteps - 1);
    await held.reached;
    final interrupted = rig.driver.interrupt();
    held.release();
    await interrupted;

    final result = await rig.admitted.done;

    expect(rig.req('s1'), containsPair('reason', 'dropped: step limit'));
    expect(rig.req('s2'), containsPair('reason', 'dropped: cancelled'));
    expect(result.state, 'cancelled');
    expect(rig.req('r1'), containsPair('state', 'completed'));
    expect((rig.req('r1')!['outcome'] as Map)['state'], 'cancelled');
    expect(rig.provider.requests, hasLength(maxSteps));
    // Two hundred real steps: the generous hang guard the other step-limit
    // tests use, not a timing assertion.
  }, timeout: const Timeout(Duration(minutes: 5)));
}
