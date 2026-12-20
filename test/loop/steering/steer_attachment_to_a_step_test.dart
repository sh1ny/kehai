import 'package:kehai/kehai.dart';
import 'package:test/test.dart';

import '../../support/steering_support.dart';

// turn-steering → Steer attachment to a step.
void main() {
  test('Delivery after tool calls', () async {
    final tool = GatedTool();
    final rig = await SteerRig.create(
      [callStep('c1'), textOnly('done')],
      tools: {'read': tool},
    );
    addTearDown(rig.close);
    await rig.start('r1', 'go');
    await tool.started.future;

    expect(await rig.steer('s1', 'use the fake clock'), isA<SteerAdmitted>());
    tool.gate.complete();
    final result = await rig.admitted.done;

    expect(result.state, 'done');
    final steered = rig.steps[1];
    expect(steered.value['steers'], [
      {'request': 's1', 'text': 'use the fake clock'},
    ]);
    expect(rig.steps.first.value, isNot(contains('steers')));
    expect(rig.req('s1'), containsPair('state', 'completed'));
    expect(rig.req('s1')!['outcome'], {'step': steered.key});
  });

  test('Two steers', () async {
    final tool = GatedTool();
    final rig = await SteerRig.create(
      [callStep('c1'), textOnly('done')],
      tools: {'read': tool},
    );
    addTearDown(rig.close);
    await rig.start('r1', 'go');
    await tool.started.future;

    expect(await rig.steer('s1', 'first'), isA<SteerAdmitted>());
    expect(await rig.steer('s2', 'second'), isA<SteerAdmitted>());
    tool.gate.complete();
    await rig.admitted.done;

    expect(rig.steps[1].value['steers'], [
      {'request': 's1', 'text': 'first'},
      {'request': 's2', 'text': 'second'},
    ]);
    // The step record lists both, then each steer completes, in order.
    final records = journalRecords(rig.writer);
    final created = records.indexWhere(
      (r) => r['path'] == 'body/steps/${rig.steps[1].key}' && r['op'] == 'set',
    );
    expect(records[created + 1]['path'], 'meta/requests/s1');
    expect(records[created + 2]['path'], 'meta/requests/s2');
  });

  test('Steer arriving during the step', () async {
    final tool = GatedTool();
    final rig = await SteerRig.create(
      [callStep('c1'), textOnly('reading'), textOnly('done')],
      tools: {'read': tool},
    );
    addTearDown(rig.close);
    rig.provider.hold(1);
    await rig.start('r1', 'go');
    await tool.started.future;
    await rig.steer('s1', 'first');
    tool.gate.complete();
    // Step 2 is created with s1 and its request is held.
    await rig.provider.reached(1);

    expect(await rig.steer('s2', 'second'), isA<SteerAdmitted>());
    rig.provider.release(1);
    await rig.admitted.done;

    expect(rig.steeredTexts, [
      ['first'],
      ['second'],
    ]);
    expect(rig.req('s2')!['outcome'], {'step': rig.steps[2].key});
  });
}
