import 'package:kehai/kehai.dart';
import 'package:test/test.dart';

import '../../support/steering_support.dart';

// turn-steering → Submit outcome after a stale attachment.
void main() {
  test('Stale attachment, then a resync', () async {
    final tool = GatedTool();
    final rig = await SteerRig.create(
      [callStep('c1'), textOnly('lint done')],
      tools: {'read': tool},
    );
    addTearDown(rig.close);
    final first = await rig.start('r1', 'go');
    await tool.started.future;
    await rig.steer('s1', 'fix');
    // Set after the first build: its first call is the steered build.
    var builds = 0;
    rig.onCaptured = () async {
      if (++builds != 1) return;
      await rig.writer.apply(
        JournalRecord(
          turn: rig.writer.currentTurn,
          path: 'body/exchanges/${first.exchange}',
          op: Op.merge,
          value: {'state': 'stopped'},
        ),
      );
    };
    tool.gate.complete();
    await first.done;

    expect(rig.req('r1')!['state'], 'completed');
    expect(rig.req('r1')!['outcome'], {
      'exchange': first.exchange,
      'state': 'cancelled',
      'reason': 'stale exchange',
    });
    expect(rig.driver.busy, isFalse);
    rig.onCaptured = null;
    final next = await rig.driver.submit(
      id: 'r2',
      text: 'then lint',
      turn: rig.writer.currentTurn,
    );
    expect(next, isA<SubmitAdmitted>());
    await (next as SubmitAdmitted).done;
  });
}
