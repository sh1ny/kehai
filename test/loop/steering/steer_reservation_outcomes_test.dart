import 'package:kehai/kehai.dart';
import 'package:test/test.dart';

import '../../support/steering_support.dart';

// turn-steering → Steer reservation outcomes.
void main() {
  test('Collision on a reserved steer', () async {
    final rig = await SteerRig.create([
      textOnly('first answer'),
      textOnly('done'),
    ]);
    addTearDown(rig.close);
    rig.provider.hold(0);
    await rig.start('r1', 'go');
    await rig.provider.reached(0);

    // Both pass the lookup and reserve before either admission commits.
    final a = rig.steer('s1', 'keep this');
    final b = rig.steer('s1', 'never attached');
    rig.provider.release(0);

    expect(await a, isA<SteerAdmitted>());
    expect(await b, isA<SteerCollision>());
    final result = await rig.admitted.done;
    expect(result.state, 'done');
    final admissions = journalRecords(rig.writer)
        .where((r) => r['path'] == 'meta/requests/s1' && r['op'] == 'set');
    expect(admissions, hasLength(1));
    expect(rig.steeredTexts, [
      ['keep this'],
    ]);
  });

  test('Duplicate of a delivered steer', () async {
    final first = GatedTool();
    final rig = await SteerRig.create(
      [callStep('c1'), callStep('c2'), textOnly('done')],
      tools: {'read': first},
    );
    addTearDown(rig.close);
    await rig.start('r1', 'go');
    await first.started.future;
    await rig.steer('s1', 'fix');
    rig.provider.hold(1);
    first.gate.complete();
    await rig.provider.reached(1);

    final again = await rig.steer('s1', 'fix');

    expect(
      again,
      isA<SteerDuplicate>().having((d) => d.state, 'state', 'completed'),
    );
    rig.provider.release(1);
    await rig.admitted.done;
    expect(rig.steeredTexts, [
      ['fix'],
    ]);
    expect(rig.steps[2].value, isNot(contains('steers')));
  });

  test('Identical duplicate on a reserved steer', () async {
    final rig = await SteerRig.create([
      textOnly('first answer'),
      textOnly('done'),
    ]);
    addTearDown(rig.close);
    rig.provider.hold(0);
    await rig.start('r1', 'go');
    await rig.provider.reached(0);

    final a = rig.steer('s8', 'same');
    final b = rig.steer('s8', 'same');
    rig.provider.release(0);

    expect(await a, isA<SteerAdmitted>());
    expect(
      await b,
      isA<SteerDuplicate>().having((d) => d.state, 'state', 'admitted'),
    );
    await rig.admitted.done;
    final admissions = journalRecords(rig.writer)
        .where((r) => r['path'] == 'meta/requests/s8' && r['op'] == 'set');
    expect(admissions, hasLength(1));
    expect(rig.steeredTexts, [
      ['same'],
    ]);
    expect(rig.steps, hasLength(2));
  });
}
