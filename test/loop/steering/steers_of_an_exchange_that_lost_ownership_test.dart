import 'package:kehai/kehai.dart';
import 'package:test/test.dart';

import '../../support/steering_support.dart';

// turn-steering → Steers of an exchange that lost ownership.
void main() {
  test('Exchange removed before the steered step', () async {
    final tool = GatedTool();
    final rig = await SteerRig.create(
      [callStep('c1'), textOnly('again')],
      tools: {'read': tool},
    );
    addTearDown(rig.close);
    await rig.start('r1', 'go');
    await tool.started.future;
    await rig.steer('s1', 'use the fake clock');
    // Set after the first build: its first call is the steered build.
    var builds = 0;
    rig.onCaptured = () async {
      if (++builds != 1) return;
      // The exchange stops while the steered candidate is built.
      await rig.writer.apply(
        JournalRecord(
          turn: rig.writer.currentTurn,
          path: 'body/exchanges/${rig.admitted.exchange}',
          op: Op.merge,
          value: {'state': 'stopped'},
        ),
      );
    };
    tool.gate.complete();

    final result = await rig.admitted.done;

    expect(result.state, 'cancelled');
    expect(result.reason, 'stale exchange');
    expect(rig.req('s1'), containsPair('state', 'failed'));
    expect(rig.req('s1'), containsPair('reason', 'dropped: stale exchange'));
    expect(rig.steps, hasLength(1));
    expect(rig.steeredTexts, isEmpty);
    // The writer stays usable.
    rig.onCaptured = null;
    expect((await (await rig.start('r2', 'next')).done).state, 'done');
  });
}
