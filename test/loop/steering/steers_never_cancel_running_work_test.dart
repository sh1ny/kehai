import 'package:kehai/kehai.dart';
import 'package:test/test.dart';

import '../../support/steering_support.dart';

// turn-steering → Steers never cancel running work.
void main() {
  test('Steer during a tool call', () async {
    final tool = GatedTool();
    final rig = await SteerRig.create(
      [callStep('c1'), textOnly('done')],
      tools: {'read': tool},
    );
    addTearDown(rig.close);
    await rig.start('r1', 'go');
    await tool.started.future;

    expect(await rig.steer('s1', 'use the fake clock'), isA<SteerAdmitted>());

    // The call is still running; nothing was cancelled by the steer.
    expect(tool.finished.isCompleted, isFalse);
    expect(rig.driver.exchangeToken!.isCancelled, isFalse);
    tool.gate.complete();
    final result = await rig.admitted.done;
    expect(tool.finished.isCompleted, isTrue);
    expect(result.state, 'done');
    expect(rig.steps.first.value['state'], 'completed');
    expect(rig.steeredTexts, [
      ['use the fake clock'],
    ]);
  });
}
