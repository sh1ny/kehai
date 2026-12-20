import 'package:kehai/kehai.dart';
import 'package:test/test.dart';

import '../../support/steering_support.dart';

// turn-steering → Steers and rewind.
void main() {
  test('Rewind past delivery', () async {
    final tool = GatedTool();
    final rig = await SteerRig.create(
      [
        textOnly('zero'),
        callStep('c1'),
        textOnly('steered'),
        textOnly('after'),
      ],
      tools: {'read': tool},
    );
    addTearDown(rig.close);
    await (await rig.start('r0', 'zero')).done;
    final first = await rig.start('r1', 'go');
    await tool.started.future;
    await rig.steer('s1', 'use the fake clock');
    tool.gate.complete();
    await first.done;
    expect(rig.req('s1')!['outcome'], {'step': 's-00000003'});

    await rig.writer.rewind(2);

    final sent = rig.provider.requests.length;
    final again = await rig.steer(
      's1',
      'use the fake clock',
      exchange: first.exchange,
      request: 'r1',
    );
    expect(
      again,
      isA<SteerDuplicate>().having((d) => d.state, 'state', 'completed'),
    );
    expect(rig.provider.requests, hasLength(sent));
    expect(rig.driver.busy, isFalse);
    await (await rig.start('r2', 'next')).done;
    expect(
      describe(rig.provider.requests.last),
      isNot(contains('user:use the fake clock')),
    );
  });
}
