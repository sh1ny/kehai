import 'package:kehai/kehai.dart';
import 'package:test/test.dart';

import '../../support/lineage_support.dart';
import '../../support/loop_support.dart';
import '../../support/session_support.dart';
import '../../support/steering_support.dart';

// turn-steering → Steers in rebuilt history.
void main() {
  test('Steered step failed', () async {
    final w = await createWriter(await tempDir());
    await seedExchange(w, 1, 'go', state: 'failed');
    await seedStep(w, 1, exchange: 1, output: [callEntry('c1', 'read')]);
    await seedCall(
      w,
      ResultStore(w.sessionDir),
      callId: 'c1',
      modelText: 'contents',
    );
    await seedStep(
      w,
      2,
      exchange: 1,
      state: 'failed',
      output: [textEntry('step two output')],
    );
    await listSteers(w, 2, [('s1', 'use the fake clock')]);

    final built = await builderFor(w, 'gpt-5.5').build(w.tree, turn: 3);

    expect(describe(built.request), [
      'user:go',
      'call:c1',
      'output:c1',
      'user:use the fake clock',
      'sensorium',
    ]);
  });

  test('Compaction boundary after the steer', () async {
    final w = await createWriter(await tempDir());
    await seedExchange(w, 1, 'go');
    await lineageStep(w, 1, [textEntry('one')], model: 'gpt-5.5');
    await lineageStep(w, 2, [textEntry('two')], model: 'gpt-5.5');
    await listSteers(w, 2, [('s1', 'use the fake clock')]);
    await lineageStep(w, 3, [cut('A'), textEntry('three')], model: 'gpt-5.5');

    final built = await builderFor(w, 'gpt-5.5').build(w.tree, turn: 4);

    final items = describe(built.request);
    expect(items, contains('compaction:A'));
    expect(items, isNot(contains('user:use the fake clock')));
  });

  test('Steer on the boundary step', () async {
    final w = await createWriter(await tempDir());
    await seedExchange(w, 1, 'go');
    await lineageStep(w, 1, [textEntry('one')], model: 'gpt-5.5');
    await lineageStep(w, 2, [cut('A'), textEntry('two')], model: 'gpt-5.5');
    await listSteers(w, 2, [('s2', 'second steer')]);
    await lineageStep(w, 3, [textEntry('three')], model: 'gpt-5.5');
    await listSteers(w, 3, [('s3', 'third steer')]);

    final built = await builderFor(w, 'gpt-5.5').build(w.tree, turn: 4);

    final items = describe(built.request);
    expect(items, isNot(contains('user:second steer')));
    expect(items.where((i) => i == 'user:third steer'), hasLength(1));
    expect(
      items.indexOf('user:third steer'),
      items.indexOf('assistant:three') - 1,
    );
  });
}
