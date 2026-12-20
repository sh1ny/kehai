import 'package:kehai/kehai.dart';
import 'package:test/test.dart';

import '../../support/steering_support.dart';

// turn-steering → Known steer ids answered first.
void main() {
  test('Duplicate steer', () async {
    final tool = GatedTool();
    final rig = await SteerRig.create(
      [callStep('c1'), textOnly('done')],
      tools: {'read': tool},
    );
    addTearDown(rig.close);
    await rig.start('r1', 'go');
    await tool.started.future;
    expect(await rig.steer('s1', 'fix'), isA<SteerAdmitted>());

    final again = await rig.steer('s1', 'fix');

    expect(
      again,
      isA<SteerDuplicate>().having((d) => d.state, 'state', 'admitted'),
    );
    final admissions = journalRecords(rig.writer)
        .where((r) => r['path'] == 'meta/requests/s1' && r['op'] == 'set');
    expect(admissions, hasLength(1));
    tool.gate.complete();
    await rig.admitted.done;
    expect(rig.steeredTexts, [
      ['fix'],
    ]);
  });

  test('Duplicate after the exchange ended', () async {
    final tool = GatedTool();
    final rig = await SteerRig.create(
      [callStep('c1'), textOnly('done')],
      tools: {'read': tool},
    );
    addTearDown(rig.close);
    await rig.start('r1', 'go');
    await tool.started.future;
    await rig.steer('s1', 'fix');
    tool.gate.complete();
    await rig.admitted.done;
    expect(rig.driver.busy, isFalse);

    final again = await rig.steer('s1', 'fix');

    expect(
      again,
      isA<SteerDuplicate>().having((d) => d.state, 'state', 'completed').having(
        (d) => d.node['outcome'],
        'outcome',
        {'step': rig.steps[1].key},
      ),
    );
  });

  test('Duplicate while the queue is full', () async {
    final tool = GatedTool();
    final rig = await SteerRig.create(
      [callStep('c1'), textOnly('done')],
      tools: {'read': tool},
    );
    addTearDown(rig.close);
    await rig.start('r1', 'go');
    await tool.started.future;
    for (var i = 1; i <= 16; i++) {
      await rig.steer('s$i', 'steer $i');
    }

    final again = await rig.steer('s3', 'steer 3');

    expect(
      again,
      isA<SteerDuplicate>().having((d) => d.state, 'state', 'admitted'),
    );
    tool.gate.complete();
    await rig.admitted.done;
  });

  test('Collision while idle', () async {
    final rig = await SteerRig.create([textOnly('done')]);
    addTearDown(rig.close);
    await (await rig.start('r1', 'go')).done;

    final outcome = await rig.steer('r1', 'go');

    expect(outcome, isA<SteerCollision>());
  });
}
