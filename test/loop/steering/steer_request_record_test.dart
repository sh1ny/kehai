import 'package:kehai/kehai.dart';
import 'package:test/test.dart';

import '../../support/steering_support.dart';

// turn-steering → Steer request record.
void main() {
  test('Admitted steer', () async {
    final tool = GatedTool();
    final rig = await SteerRig.create(
      [callStep('c1'), textOnly('done')],
      tools: {'read': tool},
    );
    addTearDown(rig.close);
    await rig.start('r1', 'go');
    await tool.started.future;
    final before = journalRecords(rig.writer).length;

    expect(await rig.steer('s1', 'use the fake clock'), isA<SteerAdmitted>());

    final added = journalRecords(rig.writer).sublist(before);
    expect(added, hasLength(1));
    expect(added.single['path'], 'meta/requests/s1');
    expect(added.single['op'], 'set');
    final node = rig.req('s1')!;
    expect(node['state'], 'admitted');
    expect(node['details'], {
      'kind': 'steer',
      'exchange': rig.admitted.exchange,
      'request': 'r1',
      'text': 'use the fake clock',
      'order': 1,
    });
    tool.gate.complete();
    await rig.admitted.done;
  });

  test('Order continues after attachment', () async {
    final first = GatedTool();
    final rig = await SteerRig.create(
      [callStep('c1'), callStep('c2'), textOnly('done')],
      tools: {'read': first},
    );
    addTearDown(rig.close);
    await rig.start('r1', 'go');
    await first.started.future;
    await rig.steer('s1', 'one');
    rig.provider.hold(1);
    first.gate.complete();
    await rig.provider.reached(1);
    expect(rig.req('s1')!['state'], 'completed');

    expect(await rig.steer('s2', 'two'), isA<SteerAdmitted>());

    expect((rig.req('s2')!['details']! as Map)['order'], 2);
    rig.provider.release(1);
    await rig.admitted.done;
  });
}
