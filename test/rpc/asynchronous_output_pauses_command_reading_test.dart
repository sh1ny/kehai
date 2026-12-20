import 'package:test/test.dart';

import '../support/fake_provider.dart';
import '../support/gated_sink.dart';
import '../support/result_read_support.dart';
import '../support/rpc_support.dart';

const _limit = 1024 * 1024;

/// A rig whose output flush is held: the initial one with [initial], else
/// the next one after the snapshot was read.
Future<(RpcRig, HeldFlush, TestOpener)> _held({bool initial = false}) async {
  late HeldFlush held;
  final opener = TestOpener((inner, _) => TestChunks(inner, gated: true));
  final rig = await rpcRig(
    FakeProvider.steps(const []),
    output: (inner) {
      final sink = GatedSink(inner);
      if (initial) held = sink.holdNext();
      return sink;
    },
    openResult: opener.call,
  );
  if (initial) {
    await held.reached;
    return (rig, held, opener);
  }
  await rig.nextOfType('snapshot');
  final sink = rig.server.output as GatedSink;
  held = sink.holdNext();
  rig.answerer.withdraw('hold');
  await held.reached;
  return (rig, held, opener);
}

/// Charges reliable output up to [target] bytes with one `withdraw`, an
/// asynchronous producer outside command handling.
void _chargeTo(RpcRig rig, int target) {
  final need = target - rig.server.pendingReliableBytes;
  rig.answerer.withdraw(
    'k' * (need - wireSize({'type': 'withdraw', 'key': ''})),
  );
  expect(rig.server.pendingReliableBytes, target);
}

/// Sends `status` [id] and reports whether it was dispatched: its reply is
/// charged at once.
Future<bool> _dispatched(RpcRig rig, String id) async {
  final before = rig.server.pendingReliableBytes;
  rig.send({'type': 'status', 'id': id});
  await pumpEventQueue();
  return rig.server.pendingReliableBytes > before;
}

// engine-rpc → Asynchronous output pauses command reading.
void main() {
  test('Asynchronous result crosses the reliable-output threshold', () async {
    final (rig, held, opener) = await _held();
    final handle = await seedLines(rig, ['x' * 2000]);
    sendRead(rig, 'q1', handle, from: 1, lines: 1);
    await until(() => opener.opened.isNotEmpty);
    await opener.opened.single.waiting;
    _chargeTo(rig, _limit - 100);

    opener.opened.single.open();
    await until(() => rig.server.pendingReliableBytes > _limit);
    expect(await _dispatched(rig, 'waiting'), isFalse);

    held.release();
    final waiting = await rig.answerTo('waiting');
    final reply = await rig.answerTo('q1');
    expect(answersTo(rig, 'q1'), hasLength(1));
    expect(answersTo(rig, 'waiting'), hasLength(1));
    expect(reply['lines'], ['x' * 2000]);
    expect(rig.events.indexOf(reply), lessThan(rig.events.indexOf(waiting)));
  });

  test('Output exactly at the threshold', () async {
    final (atLimit, heldAt, _) = await _held();
    _chargeTo(atLimit, _limit);
    expect(await _dispatched(atLimit, 'w1'), isTrue);
    heldAt.release();
    expect((await atLimit.answerTo('w1'))['state'], 'not-admitted');

    final (over, heldOver, _) = await _held();
    _chargeTo(over, _limit + 1);
    expect(await _dispatched(over, 'w2'), isFalse);
    heldOver.release();
    expect((await over.answerTo('w2'))['state'], 'not-admitted');
    expect(answersTo(over, 'w2'), hasLength(1));
  });

  test('Initial snapshot reservation at the threshold', () async {
    final (atLimit, heldAt, _) = await _held(initial: true);
    final initialCharge = atLimit.server.pendingReliableBytes;
    _chargeTo(atLimit, _limit);
    expect(await _dispatched(atLimit, 'w1'), isTrue);
    heldAt.release();
    expect((await atLimit.answerTo('w1'))['state'], 'not-admitted');
    final hello = await atLimit.nextOfType('hello');
    expect(initialCharge, wireSize(hello) + 32768);

    final (over, heldOver, _) = await _held(initial: true);
    _chargeTo(over, _limit + 1);
    expect(await _dispatched(over, 'w2'), isFalse);
    heldOver.release();
    expect((await over.answerTo('w2'))['state'], 'not-admitted');
  });
}
