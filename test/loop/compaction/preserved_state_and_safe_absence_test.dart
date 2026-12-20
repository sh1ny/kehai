import 'package:kehai/kehai.dart';
import 'package:test/test.dart';

import '../../support/lineage_support.dart';
import '../../support/loop_support.dart';
import '../../support/session_support.dart';

void main() {
  test('Replay and fork after compaction', () async {
    final root = await tempDir();
    var w = await createWriter(root);
    final store = ResultStore(w.sessionDir);
    const kept = 'verbatim\r\n✓\n</sensorium>';
    await seedExchange(w, 1, 'go');
    final ref = await seedResult(w, store, 'full output');
    await w.apply(rec(1, 'scratch/goal', Op.set, kept));
    expect((await w.admit('req-1', 'f1')).isNew, isTrue);
    await w.complete('req-1', {'exchange': 'x-1'});
    await lineageStep(w, 1, [cut('A'), textEntry('ready')], model: 'm');
    final handle = '${ref['handle']}';

    // Replay: the journal read again from the start.
    await w.close();
    w = await SessionWriter.open(w.sessionDir);
    addTearDown(() => w.close());
    expect(w.tree.get(SessionPath.parse('scratch/goal')), kept);
    expect(
      resolveHandle(w.tree, w.sessionDir, handle).file.readAsStringSync(),
      'full output',
    );
    final again = await w.admit('req-1', 'f1');
    expect(again.isNew, isFalse);
    expect(again.node?['outcome'], {'exchange': 'x-1'});

    // Fork at a turn that keeps the boundary.
    final fork = await w.fork(1);
    final child = await SessionWriter.open(fork.childDir);
    addTearDown(child.close);
    expect(
      (child.tree.get(SessionPath.parse('body/steps/s-00000001'))!
          as Map)['output'],
      anyElement(equals(cut('A'))),
    );
    expect(child.tree.get(SessionPath.parse('scratch/goal')), kept);
    expect(
      resolveHandle(
        child.tree,
        child.sessionDir,
        handle,
      ).file.readAsStringSync(),
      'full output',
    );
    expect(child.tree.get(SessionPath.parse('meta/requests')), isEmpty);
    expect((await child.admit('req-1', 'f1')).isNew, isTrue);
  });

  test('Mixed lineage history', () async {
    final w = await createWriter(await tempDir());
    addTearDown(w.close);
    await seedExchange(w, 1, 'go');
    await lineageStep(w, 1, [cut('older')], model: 'm');
    // The latest boundary is incompatible: another instruction digest.
    await lineageStep(
      w,
      2,
      [cut('newer')],
      model: 'm',
      lineage: lineageOf('m', instructions: 'other'),
    );

    await expectLater(
      builderFor(w, 'm').build(w.tree, turn: 3),
      throwsA(predicate((e) => '$e'.contains('incompatible continuity'))),
    );

    // A suffix reasoning item whose only mismatch is not the model.
    final v = await createWriter(await tempDir());
    addTearDown(v.close);
    await seedExchange(v, 1, 'go');
    await lineageStep(v, 1, [cut('A')], model: 'm');
    await lineageStep(
      v,
      2,
      [thought('r2')],
      model: 'm',
      lineage: lineageOf('m', instructions: 'other'),
    );
    await expectLater(
      builderFor(v, 'm').build(v.tree, turn: 3),
      throwsA(predicate((e) => '$e'.contains('incompatible continuity'))),
    );
  });
}
