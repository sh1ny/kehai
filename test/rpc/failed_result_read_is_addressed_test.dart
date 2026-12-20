import 'package:test/test.dart';

import '../support/fake_provider.dart';
import '../support/gated_sink.dart';
import '../support/result_read_support.dart';
import '../support/rpc_support.dart';

// engine-rpc → Failed result read is addressed.
void main() {
  test('File read fails after dispatch', () async {
    final opener = TestOpener(
      (inner, index) => TestChunks(inner, failAt: index == 0 ? 1 : null),
    );
    final rig = await rpcRig(
      FakeProvider.steps(const []),
      openResult: opener.call,
    );
    await rig.nextOfType('snapshot');
    final handle = await seedLines(rig, ['first']);
    final short = await seedLines(rig, ['short'], callId: 'call-2');
    sendRead(rig, 'p1', handle, from: 1, lines: 1);
    for (var i = 2; i <= 4; i++) {
      sendRead(rig, 'p$i', short);
    }

    final failed = await rig.answerTo('p1');
    for (var i = 2; i <= 4; i++) {
      expect((await rig.answerTo('p$i'))['lines'], ['short']);
    }

    expect(failed['type'], 'error');
    expect(failed['message'], startsWith('result read failed: read failed'));
    expect(answersTo(rig, 'p1'), hasLength(1));
    await until(() => opener.opened.every((s) => s.closed));
    await pumpEventQueue();
    sendRead(rig, 'p5', short);
    expect((await rig.answerTo('p5'))['type'], 'reply');
  });

  test('File failure after the timeout', () async {
    final clock = FakeClock();
    final opener = TestOpener(
      (inner, index) =>
          TestChunks(inner, gated: index == 0, failAt: index == 0 ? 1 : null),
    );
    final rig = await rpcRig(
      FakeProvider.steps(const []),
      openResult: opener.call,
      startTimer: clock.start,
    );
    await rig.nextOfType('snapshot');
    final handle = await seedLines(rig, ['one']);
    sendRead(rig, 'p1', handle);
    await until(() => opener.opened.isNotEmpty);
    await opener.opened.first.waiting;
    clock.elapse(const Duration(seconds: 10));
    expect((await rig.answerTo('p1'))['message'], 'result read timed out');
    for (var i = 2; i <= 4; i++) {
      sendRead(rig, 'p$i', handle);
      await rig.answerTo('p$i');
    }

    opener.opened.first.open();
    await until(() => opener.opened.first.closed);
    await pumpEventQueue();

    expect(answersTo(rig, 'p1'), hasLength(1));
    sendRead(rig, 'p5', handle);
    expect((await rig.answerTo('p5'))['lines'], ['one']);
  });
}
