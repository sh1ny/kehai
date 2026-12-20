import 'package:test/test.dart';

import '../support/fake_provider.dart';
import '../support/gated_sink.dart';
import '../support/result_read_support.dart';
import '../support/rpc_support.dart';

/// A rig whose reads wait at gates, on a fake clock, with one stored result.
Future<(RpcRig, TestOpener, FakeClock, String)> _gatedRig() async {
  final clock = FakeClock();
  final opener = TestOpener((inner, _) => TestChunks(inner, gated: true));
  final rig = await rpcRig(
    FakeProvider.steps(const []),
    openResult: opener.call,
    startTimer: clock.start,
  );
  await rig.nextOfType('snapshot');
  final handle = await seedLines(rig, ['one', 'two']);
  return (rig, opener, clock, handle);
}

// engine-rpc → Result read deadline.
void main() {
  test('Read stalls past the deadline', () async {
    final (rig, opener, clock, handle) = await _gatedRig();
    sendRead(rig, 'p1', handle);
    await until(() => opener.opened.isNotEmpty);
    await opener.opened.single.waiting;
    clock.elapse(const Duration(seconds: 9, milliseconds: 999));
    await pumpEventQueue();
    expect(answersTo(rig, 'p1'), isEmpty);

    clock.elapse(const Duration(milliseconds: 1));

    expect(await rig.answerTo('p1'), {
      'type': 'error',
      'to': 'p1',
      'message': 'result read timed out',
    });
    // The stalled read still holds its slot: three more fit, a fifth not.
    for (var i = 2; i <= 4; i++) {
      sendRead(rig, 'p$i', handle);
    }
    sendRead(rig, 'p5', handle);
    expect(
      (await rig.answerTo('p5'))['message'],
      'busy: too many result reads',
    );
    expect(answersTo(rig, 'p1'), hasLength(1));
  });

  test('Late completion after the timeout', () async {
    final (rig, opener, clock, handle) = await _gatedRig();
    sendRead(rig, 'p1', handle);
    await until(() => opener.opened.isNotEmpty);
    await opener.opened.single.waiting;
    clock.elapse(const Duration(seconds: 10));
    await rig.answerTo('p1');

    opener.opened.single.open();
    await until(() => opener.opened.single.closed);
    await pumpEventQueue();

    expect(answersTo(rig, 'p1'), hasLength(1));
    expect(rig.ofType('reply').where((e) => e['to'] == 'p1'), isEmpty);
    // The slot is free again: four new reads are admitted.
    for (var i = 2; i <= 5; i++) {
      sendRead(rig, 'p$i', handle);
    }
    await until(() => opener.opened.length == 5);
    expect(
      rig.ofType('error').where((e) => '${e['message']}'.startsWith('busy')),
      isEmpty,
    );
  });

  test('Four stalled reads and another request', () async {
    final (rig, opener, clock, handle) = await _gatedRig();
    for (var i = 1; i <= 4; i++) {
      sendRead(rig, 'p$i', handle);
    }
    await until(() => opener.opened.length == 4);
    clock.elapse(const Duration(seconds: 10));
    for (var i = 1; i <= 4; i++) {
      expect((await rig.answerTo('p$i'))['message'], 'result read timed out');
    }

    sendRead(rig, 'p5', handle);
    rig.send({'type': 'status', 'id': 'q1'});

    expect(
      (await rig.answerTo('p5'))['message'],
      'busy: too many result reads',
    );
    expect((await rig.answerTo('q1'))['state'], 'not-admitted');
    expect(opener.opened, hasLength(4), reason: 'no fifth file read');
  });
}
