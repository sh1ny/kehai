import 'package:test/test.dart';

import '../../support/steering_support.dart';

// turn-steering → Steers in requests.
void main() {
  test('Request for the steered step', () async {
    final tool = GatedTool();
    final rig = await SteerRig.create(
      [callStep('c1'), textOnly('done')],
      tools: {'read': tool},
    );
    addTearDown(rig.close);
    await rig.start('r1', 'go');
    await tool.started.future;
    await rig.steer('s1', 'use the fake clock');
    tool.gate.complete();
    await rig.admitted.done;

    final items = describe(rig.provider.requests[1]);
    expect(items.sublist(items.length - 3), [
      'output:c1',
      'user:use the fake clock',
      'sensorium',
    ]);
  });

  test('Rebuilt after completion', () async {
    final tool = GatedTool();
    final rig = await SteerRig.create(
      [callStep('c1'), textOnly('step two output'), textOnly('later')],
      tools: {'read': tool},
    );
    addTearDown(rig.close);
    await rig.start('r1', 'go');
    await tool.started.future;
    await rig.steer('s1', 'use the fake clock');
    tool.gate.complete();
    await rig.admitted.done;

    await (await rig.start('r2', 'next')).done;

    final items = describe(rig.provider.requests[2]);
    expect(items.where((i) => i == 'user:use the fake clock'), hasLength(1));
    final steer = items.indexOf('user:use the fake clock');
    expect(items[steer - 1], 'output:c1');
    expect(items[steer + 1], 'assistant:step two output');
  });
}
