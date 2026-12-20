import 'package:test/test.dart';

import '../support/fake_provider.dart';
import '../support/gated_sink.dart';
import '../support/result_read_support.dart';
import '../support/rpc_support.dart';

/// A rig whose reads wait at gates, unless [gated] says otherwise, on a fake
/// clock, with one stored result.
Future<(RpcRig, TestOpener, FakeClock, String)> _rig({
  bool Function(int index)? gated,
}) async {
  final clock = FakeClock();
  final opener = TestOpener(
    (inner, index) => TestChunks(inner, gated: gated?.call(index) ?? true),
  );
  final rig = await rpcRig(
    FakeProvider.steps(const []),
    openResult: opener.call,
    startTimer: clock.start,
  );
  await rig.nextOfType('snapshot');
  return (rig, opener, clock, await seedLines(rig, ['one']));
}

bool _isBusy(Map<String, Object?> e) =>
    e['type'] == 'error' && e['message'] == 'busy: too many result reads';

// engine-rpc → Result id checked before capacity.
void main() {
  test('Reused id while every slot is held', () async {
    final (rig, opener, _, handle) = await _rig();
    for (var i = 1; i <= 4; i++) {
      sendRead(rig, 'p$i', handle);
    }
    await until(() => opener.opened.length == 4);

    sendRead(rig, 'p1', handle);
    expect((await rig.answerTo('result'))['message'], 'result id p1 in use');
    await pumpEventQueue();

    expect(rig.events.where(_isBusy), isEmpty);
    expect(opener.opened, hasLength(4), reason: 'no file operation starts');
    opener.opened.first.open();
    expect((await rig.answerTo('p1'))['lines'], ['one']);
    expect(answersTo(rig, 'result'), hasLength(1));
  });

  test('Reused id of a timed-out read', () async {
    final (rig, opener, clock, handle) = await _rig(gated: (i) => i == 0);
    sendRead(rig, 'p1', handle);
    await until(() => opener.opened.isNotEmpty);
    await opener.opened.first.waiting;
    clock.elapse(const Duration(seconds: 10));
    expect((await rig.answerTo('p1'))['message'], 'result read timed out');

    sendRead(rig, 'p1', handle);
    expect((await rig.answerTo('result'))['message'], 'result id p1 in use');

    opener.opened.first.open();
    await until(() => opener.opened.first.closed);
    await pumpEventQueue();
    final seen = rig.events.length;
    sendRead(rig, 'p1', handle);
    final admitted = await rig.answerTo('p1', from: seen);
    expect(admitted['type'], 'reply');
    expect(admitted['lines'], ['one']);
  });

  test('Fresh id after a timeout', () async {
    final (rig, opener, clock, handle) = await _rig(gated: (i) => i == 0);
    sendRead(rig, 'p1', handle);
    await until(() => opener.opened.isNotEmpty);
    await opener.opened.first.waiting;
    clock.elapse(const Duration(seconds: 10));
    await rig.answerTo('p1');

    sendRead(rig, 'p2', handle);

    expect((await rig.answerTo('p2'))['lines'], ['one']);
    expect(opener.opened.first.closed, isFalse, reason: 'p1 still blocked');
    expect(answersTo(rig, 'result'), isEmpty);
  });
}
