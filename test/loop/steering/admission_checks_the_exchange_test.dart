import 'package:kehai/kehai.dart';
import 'package:test/test.dart';

import '../../support/steering_support.dart';

// turn-steering → Admission checks the exchange.
void main() {
  JournalRecord stop(SteerRig rig) => JournalRecord(
    turn: rig.writer.currentTurn,
    path: 'body/exchanges/${rig.admitted.exchange}',
    op: Op.merge,
    value: {'state': 'stopped'},
  );

  test('Same key, other request at the queue head', () async {
    final tool = GatedTool();
    final rig = await SteerRig.create(
      [callStep('c1'), textOnly('done')],
      tools: {'read': tool},
    );
    addTearDown(rig.close);
    await rig.start('r1', 'go');
    await tool.started.future;

    // Queued ahead of the admission: the node now names another request.
    final other = rig.writer.apply(
      JournalRecord(
        turn: rig.writer.currentTurn,
        path: 'body/exchanges/${rig.admitted.exchange}',
        op: Op.merge,
        value: {'request': 'r2'},
      ),
    );
    final steer = rig.steer('s5', 'not for r2');
    await other;

    expect(
      await steer,
      isA<SteerDropped>().having(
        (d) => d.reason,
        'reason',
        'dropped: stale exchange',
      ),
    );
    expect(rig.req('s5'), containsPair('state', 'failed'));
    expect(rig.req('s5'), containsPair('reason', 'dropped: stale exchange'));
    tool.gate.complete();
    await rig.admitted.done;
    expect(rig.steeredTexts, isEmpty);
  });

  test('Admission queued behind a refused attachment', () async {
    final tool = GatedTool();
    final rig = await SteerRig.create([callStep('c1')], tools: {'read': tool});
    addTearDown(rig.close);
    await rig.start('r1', 'go');
    await tool.started.future;
    await rig.steer('s1', 'first');
    // Set after the first build: its first call is the steered build.
    var builds = 0;
    rig.onCaptured = () async {
      if (++builds == 1) await rig.writer.apply(stop(rig));
    };
    late Future<SteerOutcome> s3;
    rig.onAttachQueued = (_) => s3 = rig.steer('s3', 'behind');
    tool.gate.complete();
    await rig.admitted.done;

    expect(rig.req('s1'), containsPair('reason', 'dropped: stale exchange'));
    expect(
      await s3,
      isA<SteerDropped>().having(
        (d) => d.reason,
        'reason',
        'dropped: stale exchange',
      ),
    );
    expect(rig.req('s3'), containsPair('state', 'failed'));
    expect(rig.req('s3'), containsPair('reason', 'dropped: stale exchange'));
  });

  test('Admission waiting for write-gate credit', () async {
    final tool = GatedTool();
    final rig = await SteerRig.create([callStep('c1')], tools: {'read': tool});
    addTearDown(rig.close);
    await rig.start('r1', 'go');
    await tool.started.future;
    await rig.steer('s1', 'first');
    late GateHolders holders;
    // Set after the first build: its first call is the steered build.
    var builds = 0;
    rig.onCaptured = () async {
      if (++builds != 1) return;
      await rig.writer.apply(stop(rig));
      holders = GateHolders(rig.runtime.writeGate);
    };
    late Future<SteerOutcome> s4;
    rig.onAttachQueued = (_) {
      // The attachment waits for a permit; s4's admission waits behind it.
      s4 = rig.steer('s4', 'waiting');
      holders.releaseAll();
    };
    tool.gate.complete();
    await rig.admitted.done;

    expect(await s4, isA<SteerDropped>());
    expect(rig.req('s4'), containsPair('reason', 'dropped: stale exchange'));
    final requests =
        rig.writer.tree.get(SessionPath.parse('meta/requests'))!
            as Map<String, Object?>;
    final admittedSteers = [
      for (final node in requests.values.cast<Map<String, Object?>>())
        if ((node['details'] as Map?)?['kind'] == 'steer' &&
            node['state'] == 'admitted')
          node,
    ];
    expect(admittedSteers, isEmpty);
  });
}
