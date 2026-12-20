import 'dart:convert';
import 'dart:io';

import 'package:kehai/kehai.dart';
import 'package:test/test.dart';

import '../support/fake_provider.dart';
import '../support/gated_sink.dart';
import '../support/rpc_support.dart';
import '../support/session_support.dart';
import '../support/steering_support.dart';

const _droppable = 16 * 1024 * 1024;
const _hangGuard = Duration(seconds: 30);

/// Closes [rig]'s writer and opens its session again, as the next writing
/// open would.
Future<SessionWriter> _reopen(RpcRig rig) async {
  await rig.writer.close();
  final reopened = await SessionWriter.open(rig.writer.sessionDir);
  addTearDown(reopened.close);
  return reopened;
}

/// The rewind updates written from event [from] on.
List<Map<String, Object?>> _rewindUpdates(RpcRig rig, int from) => [
  for (final e in rig.events.skip(from))
    if (e['type'] == 'update' &&
        (e['record']! as Map<String, Object?>)['op'] == 'rewind')
      e,
];

/// Checks one resync from event [from] on, followed by a snapshot of the
/// engine's tree at the journal's committed length.
Future<Map<String, Object?>> _oneResync(RpcRig rig, int from) async {
  final resync = await rig.nextOfType('resync', from: from);
  final at = rig.events.indexOf(resync);
  final snapshot = await rig.nextOfType('snapshot', from: at + 1);
  expect(rig.events[at + 1], same(snapshot));
  expect(snapshot['offset'], rig.writer.committedLength);
  expect(snapshot['tree'], rig.writer.tree.toJson());
  expect(rig.ofType('resync'), hasLength(1));
  return snapshot;
}

/// A rig running request r1, whose call c1 waits until [GatedTool.gate]
/// opens, with steer s1 admitted; [beforeAttach] runs before the steered
/// step's attachment enters the write gate.
Future<(RpcRig, GatedTool, FakeProvider)> _steered({
  Future<void> Function(RpcRig rig)? beforeAttach,
  void Function(int turn)? attachQueued,
  void Function(HookedIo io)? hooked,
}) async {
  final tool = GatedTool();
  final provider = FakeProvider.steps([callStep('c1'), textOnly('done')]);
  late final RpcRig rig;
  rig = await rpcRig(
    provider,
    tools: {'read': tool},
    hooked: hooked,
    seams: DriverSeams(
      attachQueued: attachQueued,
      beforeAttach: (_) async => beforeAttach?.call(rig),
    ),
  );
  await rig.nextOfType('snapshot');
  submitOver(rig, 'r1');
  await tool.started.future;
  steerOver(rig, 's1', 'also check b', exchange: exchangeOf(rig.writer, 'r1'));
  expect(await rig.answerTo('s1'), containsPair('state', 'admitted'));
  return (rig, tool, provider);
}

// engine-rpc → Materialization then ordered updates.
void main() {
  test('Client tree matches the engine', () async {
    final rig = await rpcRig(FakeProvider.steps([textOnly('hello')]));
    final snapshot = await rig.nextOfType('snapshot');
    expect(snapshot['offset'], rig.writer.committedLength);

    submitOver(rig, 'r1');
    await rig.requestSettled('r1');

    final updates = rig.ofType('update');
    expect(updates.first['offset'], snapshot['offset']);
    final offsets = [for (final u in updates) u['offset']! as int];
    expect([...offsets]..sort(), offsets);
    expect(mirrorOf(rig.events)!.toJson(), rig.writer.tree.toJson());
    expect(rig.ofType('resync'), isEmpty);
  });

  test('Shutdown commits after update publication stops', () async {
    late GateHolders holders;
    var queued = false;
    final (rig, tool, provider) = await _steered(
      beforeAttach: (rig) async => holders = GateHolders(rig.runtime.writeGate),
      attachQueued: (_) => queued = true,
    );
    tool.gate.complete();
    await until(() => queued);

    await rig.closeInput();
    await pumpEventQueue();
    holders.releaseAll();

    expect(await rig.exit.timeout(_hangGuard), 0);
    expect(rig.ofType('resync'), isEmpty);
    final reopened = await _reopen(rig);
    final s1 = requestOf(reopened, 's1');
    expect(s1, containsPair('state', 'failed'));
    expect(s1, containsPair('reason', 'dropped: cancelled'));
    expect(provider.requests, hasLength(1), reason: 'the steer not delivered');
  });

  test('Shutdown after the attachment decision', () async {
    late JournalHold hold;
    final (rig, tool, _) = await _steered(
      hooked: (io) => hold = JournalHolds(io).holdWhen(
        (l) => l.contains('"body/steps/') && l.contains('"also check b"'),
      ),
    );
    tool.gate.complete();
    await hold.reached;

    await rig.closeInput();
    await pumpEventQueue();
    hold.release();

    expect(await rig.exit.timeout(_hangGuard), 0);
    expect(rig.ofType('resync'), isEmpty);
    final reopened = await _reopen(rig);
    final s1 = requestOf(reopened, 's1')!;
    expect(s1['state'], 'completed');
    final step = (s1['outcome']! as Map<String, Object?>)['step']! as String;
    final recorded = reopened.tree.get(SessionPath.parse('body/steps/$step'));
    expect(recorded, isA<Map<String, Object?>>());
    expect(jsonEncode(recorded), contains('also check b'));
  });

  test('Commit before initial snapshot materialization', () async {
    late HeldFlush held;
    final rig = await rpcRig(
      FakeProvider.steps(const []),
      output: (inner) {
        final sink = GatedSink(inner);
        held = sink.holdNext();
        return sink;
      },
    );
    await held.reached;
    final early = await rig.writer.apply(rec(1, 'body/early', Op.set, 1));

    held.release();
    final snapshot = await rig.nextOfType('snapshot');
    expect((snapshot['tree']! as Map<String, Object?>)['body'], {'early': 1});
    final skipped = rig.ofType('update').single;
    expect(skipped['offset'], early.offset);
    expect(early.offset, lessThan(snapshot['offset']! as int));
    await rig.writer.apply(rec(1, 'body/late', Op.set, 2));
    final next = await rig.next(
      (e) => e['type'] == 'update' && e['offset'] == snapshot['offset'],
    );

    expect((next['record']! as Map<String, Object?>)['path'], 'body/late');
    await expectConverges(rig);
    expect(rig.writer.tree.toJson()['body'], {'early': 1, 'late': 2});
  });

  test('Rewind committed', () async {
    final rig = await rpcRig(FakeProvider.steps(const []));
    await rig.nextOfType('snapshot');
    await rig.writer.apply(rec(1, 'body/a', Op.set, 1));
    await rig.writer.apply(rec(2, 'body/b', Op.set, 2));

    final rewind = await rig.writer.rewind(1);

    final resync = await rig.nextOfType('resync');
    final at = rig.events.indexOf(resync);
    expect(rig.events[at - 1]['offset'], rewind.offset);
    expect(_rewindUpdates(rig, 0), hasLength(1));
    final snapshot = await rig.nextOfType('snapshot', from: at + 1);
    expect(rig.events[at + 1], same(snapshot));
    expect((snapshot['tree']! as Map<String, Object?>)['body'], {'a': 1});
    expect(mirrorOf(rig.events)!.toJson(), snapshot['tree']);
  });

  test('Rewind crosses the droppable limit', () async {
    final rig = await rpcRig(
      FakeProvider.steps(const []),
      output: GatedSink.new,
      hooked: (io) => io.skipFlush = true,
    );
    await rig.nextOfType('snapshot');
    await rig.writer.apply(rec(1, 'body/a', Op.set, 1));
    final held = await holdOutput(rig);
    final from = rig.events.length;
    for (var i = 0; i < 15; i++) {
      await rig.writer.apply(rec(2, 'body/f$i', Op.set, 'x' * (1024 * 1024)));
    }
    // A probe gives the encoding overhead of one such update.
    final before = rig.server.pendingDroppableBytes;
    await rig.writer.apply(rec(2, 'body/pr', Op.set, 'x' * 1000));
    final overhead = rig.server.pendingDroppableBytes - before - 1000;
    final room = _droppable - rig.server.pendingDroppableBytes;
    await rig.writer.apply(
      rec(2, 'body/fl', Op.set, 'x' * (room - overhead - 30)),
    );
    expect(rig.server.pendingDroppableBytes, _droppable - 30);
    expect(rig.server.resyncPending, isFalse);

    await rig.writer.rewind(1);

    expect(rig.server.resyncPending, isTrue);
    expect(rig.server.pendingDroppableBytes, 0);
    held.release();
    final snapshot = await _oneResync(rig, from);
    expect(_rewindUpdates(rig, from), isEmpty, reason: 'discarded');
    expect((snapshot['tree']! as Map<String, Object?>)['body'], {'a': 1});
    await expectConverges(rig);
  });

  test('Rewind while a resync is pending', () async {
    final rig = await rpcRig(
      FakeProvider.steps(const []),
      output: GatedSink.new,
      hooked: (io) => io.skipFlush = true,
    );
    await rig.nextOfType('snapshot');
    await rig.writer.apply(rec(1, 'body/a', Op.set, 1));
    final held = await holdOutput(rig);
    final from = rig.events.length;
    for (var i = 0; i < 17; i++) {
      await rig.writer.apply(rec(2, 'body/f$i', Op.set, 'x' * (1024 * 1024)));
    }
    await rig.writer.apply(rec(2, 'body/kept', Op.set, 'k'));
    expect(rig.server.resyncPending, isTrue);

    await rig.writer.rewind(1);
    await rig.writer.apply(rec(2, 'body/after', Op.set, 'z'));
    held.release();

    final snapshot = await _oneResync(rig, from);
    expect(_rewindUpdates(rig, from), isEmpty);
    expect((snapshot['tree']! as Map<String, Object?>)['body'], {
      'a': 1,
      'after': 'z',
    });
    expect(rig.ofType('snapshot'), hasLength(2));
    await expectConverges(rig);
  });

  test('Offsets after resume', () async {
    final root = await tempDir();
    final first = await SessionWriter.create(Directory(root.path));
    await first.apply(rec(1, 'body/a', Op.set, 1));
    final committed = first.committedLength;
    await first.close();
    final journal = journalOf(first.sessionDir);
    journal.writeAsBytesSync(
      utf8.encode('{"turn":2,"pa'),
      mode: FileMode.append,
    );

    final rig = await rpcRig(
      FakeProvider.steps(const []),
      resumeSession: first.sessionDir,
    );
    final snapshot = await rig.nextOfType('snapshot');

    expect(rig.writer.tornTail, isNotNull);
    expect(journal.lengthSync(), committed);
    expect(snapshot['offset'], committed);
    expect(snapshot['offset'], rig.writer.committedLength);
    await rig.writer.apply(rec(1, 'body/b', Op.set, 2));
    final update = await rig.nextOfType('update');
    expect(update['offset'], committed, reason: 'no earlier offset is valid');
    await expectConverges(rig);
  });

  test('Torn tail followed by request recovery', () async {
    final root = await tempDir();
    final first = await SessionWriter.create(Directory(root.path));
    await first.admit('q7', 'fp-q7');
    await first.close();
    final journal = journalOf(first.sessionDir);
    journal.writeAsBytesSync(
      utf8.encode('{"turn":2,"pa'),
      mode: FileMode.append,
    );
    final cut = first.committedLength;

    final rig = await rpcRig(
      FakeProvider.steps(const []),
      resumeSession: first.sessionDir,
    );
    final snapshot = await rig.nextOfType('snapshot');

    final q7 = SessionTree.fromJson(snapshot['tree']! as Map<Object?, Object?>)
        .get(SessionPath.parse('meta/requests/q7'));
    expect(q7, containsPair('state', 'interrupted'));
    expect(q7, containsPair('reason', 'effect-uncertain'));
    expect(snapshot['offset'], rig.writer.committedLength);
    expect(snapshot['offset']! as int, greaterThan(cut));
    await rig.writer.apply(rec(1, 'body/next', Op.set, 1));
    final update = await rig.nextOfType('update');
    expect(update['offset'], snapshot['offset']);
    await expectConverges(rig);
    final mirror = mirrorOf(rig.events)!;
    expect(mirror.get(SessionPath.parse('body/next')), 1);
    expect(rig.ofType('update'), hasLength(1), reason: 'applied once');
  });
}
