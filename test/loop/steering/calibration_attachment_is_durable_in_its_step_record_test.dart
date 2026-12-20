import 'package:kehai/kehai.dart';
import 'package:test/test.dart';

import '../../support/steering_support.dart';

// turn-steering → Calibration attachment is durable in its step record.
void main() {
  test(
    'Reopen after a calibration attachment before steer completion',
    () async {
      final tool = GatedTool();
      final rig = await SteerRig.create(
        [
          [
            CompactionItem(compactionItem('A'), outputIndex: 0),
            readAt('c1', 1),
            toolUse,
          ],
          textOnly('unused'),
        ],
        tools: {'read': tool},
        config: nativeSettings(),
        providerId: 'openai',
        model: 'gpt-5.5',
        estimate: 5000,
      );
      addTearDown(rig.close);
      await rig.start('r1', 'go');
      await tool.started.future;
      await rig.steer('s1', 'use the fake clock');
      // The engine dies right after the step record: s1's completion fails.
      rig.holds.failWhen = (l) =>
          l.contains('"meta/requests/s1"') && l.contains('"completed"');
      tool.gate.complete();
      await expectLater(rig.admitted.done, throwsA(anything));
      expect(rig.provider.requests, hasLength(1));
      await rig.close();

      final next = await SteerRig.create(
        [textOnly('never sent')],
        config: nativeSettings(),
        providerId: 'openai',
        model: 'gpt-5.5',
        estimate: 5000,
        root: rig.root,
        reopen: true,
      );
      addTearDown(next.close);
      expect(next.req('s1'), containsPair('state', 'completed'));
      expect(next.req('s1')!['outcome'], {'step': 's-00000002'});
      expect(next.stepAt(2)!['calibration'], isTrue);

      final result = await (await next.start('r2', 'next')).done;

      expect(result.state, 'stopped');
      expect(result.reason, contains('calibration allowance consumed'));
      expect(next.provider.requests, isEmpty);
    },
  );
}
