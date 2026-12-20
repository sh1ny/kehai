import 'package:test/test.dart';

import '../support/fake_provider.dart';
import '../support/gated_sink.dart';
import '../support/result_read_support.dart';
import '../support/rpc_support.dart';
import '../support/steering_support.dart';

const _hangGuard = Duration(seconds: 30);

/// Replies or errors that answered a read.
List<Map<String, Object?>> _readAnswers(RpcRig rig, String id) =>
    answersTo(rig, id);

// engine-rpc → Result reads at shutdown.
void main() {
  test('Shutdown during a read', () async {
    final opener = TestOpener((inner, _) => TestChunks(inner, gated: true));
    final rig = await rpcRig(
      FakeProvider.steps(const []),
      openResult: opener.call,
    );
    await rig.nextOfType('snapshot');
    // A page of this result takes several chunks: the read is long.
    final handle = await seedLines(rig, [
      for (var i = 0; i < 400; i++) 'y' * 1000,
    ]);
    sendRead(rig, 'p1', handle, lines: 400);
    await until(() => opener.opened.isNotEmpty);
    final source = opener.opened.single;
    await source.waiting;

    await rig.closeInput();
    expect(await rig.exit.timeout(_hangGuard), 0);

    source.open();
    await until(() => source.closed);
    await pumpEventQueue();
    expect(source.reads, 1, reason: 'stopped at its next chunk');
    expect(_readAnswers(rig, 'p1'), isEmpty);
  });

  test('End of input with a file gate that never opens', () async {
    final opener = TestOpener((inner, _) => TestChunks(inner, gated: true));
    final rig = await rpcRig(
      FakeProvider.steps(const []),
      openResult: opener.call,
    );
    await rig.nextOfType('snapshot');
    final handle = await seedLines(rig, ['one']);
    sendRead(rig, 'p1', handle);
    await until(() => opener.opened.isNotEmpty);
    await opener.opened.single.waiting;

    await rig.closeInput();

    expect(await rig.exit.timeout(_hangGuard), 0);
    expect(opener.opened.single.closed, isFalse, reason: 'gate still closed');
    expect(_readAnswers(rig, 'p1'), isEmpty);
  });

  test('Fatal shutdown after a read timed out', () async {
    var failWrites = false;
    final clock = FakeClock();
    final opener = TestOpener((inner, _) => TestChunks(inner, gated: true));
    final rig = await rpcRig(
      FakeProvider.steps(const []),
      openResult: opener.call,
      startTimer: clock.start,
      hooked: (io) => io.onWrite = (_) async {
        if (failWrites) throw StateError('disk gone');
      },
    );
    await rig.nextOfType('snapshot');
    final handle = await seedLines(rig, ['one']);
    sendRead(rig, 'p1', handle);
    await until(() => opener.opened.isNotEmpty);
    await opener.opened.single.waiting;
    clock.elapse(const Duration(seconds: 10));
    expect((await rig.answerTo('p1'))['message'], 'result read timed out');

    failWrites = true;
    submitOver(rig, 'r1');
    sendRead(rig, 'p2', handle);

    expect(await rig.exit.timeout(_hangGuard), isNot(0));
    expect(rig.ofType('fatal'), hasLength(1));
    expect(opener.opened.single.closed, isFalse, reason: 'gate still closed');
    expect(_readAnswers(rig, 'p1'), hasLength(1));
    expect(opener.opened, hasLength(1), reason: 'no other read starts');
    expect(_readAnswers(rig, 'p2'), isEmpty);
  });
}
