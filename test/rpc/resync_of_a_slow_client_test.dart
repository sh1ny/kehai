import 'package:kehai/kehai.dart';
import 'package:test/test.dart';

import '../support/fake_provider.dart';
import '../support/gated_sink.dart';
import '../support/result_read_support.dart';
import '../support/rpc_support.dart';
import '../support/session_support.dart';

const _mib = 1024 * 1024;
const _droppable = 16 * _mib;

/// A rig with the default limits whose output can be held, and whose
/// journal skips the disk flush, so large tests stay fast.
Future<RpcRig> _rig() async {
  final rig = await rpcRig(
    FakeProvider.steps(const []),
    output: GatedSink.new,
    hooked: (io) => io.skipFlush = true,
  );
  await rig.nextOfType('snapshot');
  return rig;
}

/// Commits [count] records of about [size] bytes each, named from [tag].
Future<void> _commit(RpcRig rig, String tag, int count, int size) async {
  for (var i = 0; i < count; i++) {
    await rig.writer.apply(rec(1, 'body/$tag$i', Op.set, 'x' * size));
  }
}

/// The event types written from [from] on.
List<Object?> _typesFrom(RpcRig rig, int from) => [
  for (final e in rig.events.skip(from)) e['type'],
];

/// Checks the replacement snapshot after the only resync: the journal folded
/// through its offset, then convergence with later updates.
Future<void> _recovers(RpcRig rig) async {
  final resync = await rig.nextOfType('resync');
  final at = rig.events.indexOf(resync);
  final snapshot = await rig.nextOfType('snapshot', from: at + 1);
  expect(rig.events[at + 1], same(snapshot));
  expect(rig.ofType('resync'), hasLength(1));
  await rig.writer.apply(rec(1, 'body/after', Op.set, 'tail'));
  await expectConverges(rig);
  expect(rig.ofType('resync'), hasLength(1));
}

// engine-rpc → Resync of a slow client.
void main() {
  test('Client stops reading', () async {
    final rig = await _rig();
    final held = await holdOutput(rig);

    await _commit(rig, 'big', 17, _mib);
    expect(rig.server.resyncPending, isTrue);
    held.release();

    await _recovers(rig);
  });

  test('Stalled reader below the droppable threshold', () async {
    final rig = await _rig();
    final held = await holdOutput(rig);
    final from = rig.events.length;

    await _commit(rig, 'n', 5000, 8);
    expect(rig.server.pendingDroppableBytes, lessThanOrEqualTo(_droppable));
    held.release();

    await expectConverges(rig);
    expect(rig.ofType('resync'), isEmpty);
    final updates = [
      for (final e in rig.events.skip(from))
        if (e['type'] == 'update') e['offset']! as int,
    ];
    expect(updates, hasLength(5000));
    expect([...updates]..sort(), updates, reason: 'in order');
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('Mixed droppable backlog crosses the limit', () async {
    final rig = await _rig();
    final held = await holdOutput(rig);

    // About 8 MB of updates and 8 MB of streams fit under 16 MiB together;
    // one more stream crosses it, though neither category does alone.
    const piece = 1000000;
    await _commit(rig, 'big', 8, piece);
    for (var i = 0; i < 8; i++) {
      rig.answerer.progress('agent', 'y' * piece);
    }
    expect(rig.server.resyncPending, isFalse);
    rig.answerer.progress('agent', 'y' * piece);

    expect(rig.server.resyncPending, isTrue);
    expect(rig.server.pendingDroppableBytes, 0, reason: 'queue discarded');
    held.release();
    await _recovers(rig);
    expect(rig.ofType('stream'), isEmpty);
  });

  test('Repeated overflow while stalled', () async {
    final rig = await _rig();
    final held = await holdOutput(rig);
    final from = rig.events.length;

    await _commit(rig, 'a', 17, _mib);
    expect(rig.server.resyncPending, isTrue);
    for (final tag in ['b', 'c']) {
      await _commit(rig, tag, 17, _mib);
      expect(rig.server.pendingDroppableBytes, 0, reason: 'nothing queued');
    }
    held.release();

    await _recovers(rig);
    expect(_typesFrom(rig, from).take(3), ['withdraw', 'resync', 'snapshot']);
    expect(rig.ofType('snapshot'), hasLength(2));
  });

  test('Commands while output is stalled', () async {
    final rig = await _rig();
    final held = await holdOutput(rig);
    final need = _mib - rig.server.pendingReliableBytes;
    rig.answerer.withdraw(
      'k' * (need - wireSize({'type': 'withdraw', 'key': ''})),
    );
    expect(rig.server.pendingReliableBytes, _mib);

    rig.send({'type': 'status', 'id': 'at-limit'});
    await pumpEventQueue();
    final charged = rig.server.pendingReliableBytes;
    expect(charged, greaterThan(_mib), reason: 'exactly 1 MiB still reads');
    expect(rig.inputPaused, isTrue);
    rig.send({'type': 'status', 'id': 'waiting'});
    await pumpEventQueue();
    expect(rig.server.pendingReliableBytes, charged, reason: 'reading paused');

    held.release();
    expect((await rig.answerTo('waiting'))['state'], 'not-admitted');
    expect((await rig.answerTo('at-limit'))['state'], 'not-admitted');
    expect(rig.inputPaused, isFalse);
  });

  test('Client keeps up', () async {
    final rig = await _rig();
    await _commit(rig, 'n', 50, 1024);
    for (var i = 0; i < 50; i++) {
      rig.answerer.progress('agent', 'step $i');
    }

    await expectConverges(rig);
    expect(rig.ofType('resync'), isEmpty);
  });

  test('Droppable overflow despite a prompt reader', () async {
    final rig = await _rig();

    rig.answerer.progress('agent', 'z' * (_droppable + 1));

    await _recovers(rig);
    expect(rig.ofType('stream'), isEmpty, reason: 'the oversized one dropped');
  });

  test('Prompt reader during rewind', () async {
    final rig = await _rig();
    await rig.writer.apply(rec(1, 'body/a', Op.set, 1));
    await rig.writer.apply(rec(2, 'body/b', Op.set, 2));

    final rewind = await rig.writer.rewind(1);

    final resync = await rig.nextOfType('resync');
    final at = rig.events.indexOf(resync);
    expect(rig.events[at - 1]['type'], 'update');
    expect(rig.events[at - 1]['offset'], rewind.offset);
    final snapshot = await rig.nextOfType('snapshot', from: at + 1);
    expect(rig.events[at + 1], same(snapshot));
    expect((snapshot['tree']! as Map<String, Object?>)['body'], {'a': 1});
    await expectConverges(rig);
  });

  test('Second rewind before the first resync is consumed', () async {
    final rig = await _rig();
    for (var turn = 1; turn <= 8; turn++) {
      await rig.writer.apply(rec(turn, 'body/t$turn', Op.set, turn));
    }
    final held = await holdOutput(rig);
    final from = rig.events.length;

    final first = await rig.writer.rewind(6);
    await rig.writer.rewind(4);
    held.release();

    final resync = await rig.nextOfType('resync', from: from);
    final at = rig.events.indexOf(resync);
    final rewinds = [
      for (final e in rig.events.skip(from))
        if (e['type'] == 'update' &&
            (e['record']! as Map<String, Object?>)['op'] == 'rewind')
          e['offset'],
    ];
    expect(rewinds, [first.offset], reason: 'no update for the second');
    final snapshot = await rig.nextOfType('snapshot', from: at + 1);
    expect(rig.events[at + 1], same(snapshot));
    expect(snapshot['turn'], 4);
    expect(rig.ofType('resync'), hasLength(1));
    await expectConverges(rig);
  });
}
