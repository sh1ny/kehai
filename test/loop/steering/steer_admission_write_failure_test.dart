import 'package:kehai/kehai.dart';
import 'package:test/test.dart';

import '../../support/steering_support.dart';

// turn-steering → Steer admission write failure.
void main() {
  /// r1 runs a held call; [arm] arms the failure before steer s2.
  Future<(SteerRig, GatedTool)> running() async {
    final tool = GatedTool();
    final rig = await SteerRig.create(
      [callStep('c1'), textOnly('never sent')],
      tools: {'read': tool},
    );
    addTearDown(rig.close);
    await rig.start('r1', 'go');
    await tool.started.future;
    return (rig, tool);
  }

  test('Admission write fails while the next step is created', () async {
    final (rig, tool) = await running();
    rig.holds.failWhen = (l) => admissionOf(l, 's2');

    await expectLater(rig.steer('s2', 'two'), throwsA(isA<StorageError>()));
    tool.gate.complete();
    await expectLater(rig.admitted.done, throwsA(isA<StorageError>()));

    expect(rig.steps, hasLength(1));
    expect(rig.provider.requests, hasLength(1));
  });

  test('Admission flush fails after the line reached the disk', () async {
    final (rig, tool) = await running();
    rig.holds.failFlushWhen = (l) => admissionOf(l, 's2');
    await expectLater(rig.steer('s2', 'two'), throwsA(isA<StorageError>()));
    tool.gate.complete();
    await expectLater(rig.admitted.done, throwsA(anything));

    final next = await resumeRig(rig);

    expect(next.req('s2'), containsPair('state', 'failed'));
    expect(next.req('s2'), containsPair('reason', 'dropped: interrupted'));
    expect(next.steeredTexts, isEmpty);
  });

  test('Admission write fails before the line reached the disk', () async {
    final (rig, tool) = await running();
    rig.holds.failWhen = (l) => admissionOf(l, 's2');
    await expectLater(rig.steer('s2', 'two'), throwsA(isA<StorageError>()));
    tool.gate.complete();
    await expectLater(rig.admitted.done, throwsA(anything));

    final next = await resumeRig(rig);

    expect(next.req('s2'), isNull);
  });
}
