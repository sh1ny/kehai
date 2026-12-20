import 'dart:convert';

import 'package:test/test.dart';

import '../support/fake_provider.dart';
import '../support/gated_sink.dart';
import '../support/result_read_support.dart';
import '../support/rpc_support.dart';

// engine-rpc → Bounded result reads.
void main() {
  test('Tail of a result', () async {
    final rig = await rpcRig(FakeProvider.steps(const []));
    await rig.nextOfType('snapshot');
    final handle = await seedLines(rig, [
      for (var i = 1; i <= 120; i++) 'line $i',
    ]);

    sendRead(rig, 'q1', handle, from: -4, lines: 4);

    expect(await rig.answerTo('q1'), {
      'type': 'reply',
      'to': 'q1',
      'ok': true,
      'from': 117,
      'last': 120,
      'total': 120,
      'cut': false,
      'lines': ['line 117', 'line 118', 'line 119', 'line 120'],
    });
  });

  test('Interrupt during a long read', () async {
    final opener = TestOpener((inner, _) => TestChunks(inner, gated: true));
    final rig = await rpcRig(
      FakeProvider.steps(const []),
      openResult: opener.call,
    );
    await rig.nextOfType('snapshot');
    final handle = await seedLines(rig, [
      for (var i = 1; i <= 20000; i++) 'row $i',
    ]);

    sendRead(rig, 'q1', handle, from: -4, lines: 4);
    await until(() => opener.opened.isNotEmpty);
    await opener.opened.single.waiting;
    rig.send({'type': 'interrupt'});
    final interrupted = await rig.answerTo('interrupt');

    expect(interrupted['running'], isFalse);
    expect(answersTo(rig, 'q1'), isEmpty);
    opener.opened.single.open();
    final reply = await rig.answerTo('q1');
    expect(reply['lines'], [
      'row 19997',
      'row 19998',
      'row 19999',
      'row 20000',
    ]);
    expect(
      rig.events.indexOf(reply),
      greaterThan(rig.events.indexOf(interrupted)),
    );
  });

  test('Client stops reading output', () async {
    late GatedSink sink;
    final opener = TestOpener((inner, _) => TestChunks(inner, gated: true));
    final rig = await rpcRig(
      FakeProvider.steps(const []),
      output: (inner) => sink = GatedSink(inner),
      openResult: opener.call,
    );
    await rig.nextOfType('snapshot');
    final big = 'b' * (60 * 1024 - 4);
    final handle = await seedLines(rig, [big]);
    sendRead(rig, 'q1', handle, from: 1, lines: 1);
    await until(() => opener.opened.isNotEmpty);
    await opener.opened.single.waiting;
    final held = sink.holdNext();
    rig.answerer.withdraw('first');
    await held.reached;
    // The stalled client: 1,000 KiB of reliable output queued in all.
    final filler = 1000 * 1024 - rig.server.pendingReliableBytes;
    rig.answerer.withdraw(
      'k' * (filler - wireSize({'type': 'withdraw', 'key': ''})),
    );
    expect(rig.server.pendingReliableBytes, 1000 * 1024);
    expect(rig.inputPaused, isFalse);

    opener.opened.single.open();
    await until(() => rig.server.pendingReliableBytes > 1000 * 1024);
    // The reply's queueing paused reading: the waiting status is not
    // dispatched, so no reply of it is charged.
    final charged = rig.server.pendingReliableBytes;
    rig.send({'type': 'status', 'id': 'waiting'});
    await pumpEventQueue();
    expect(rig.server.pendingReliableBytes, charged);
    expect(answersTo(rig, 'waiting'), isEmpty);

    held.release();
    final status = await rig.answerTo('waiting');
    final reply = await rig.answerTo('q1');
    expect(reply['lines'], [big]);
    expect(answersTo(rig, 'q1'), hasLength(1));
    expect(rig.events.indexOf(reply), lessThan(rig.events.indexOf(status)));
    final withdrawn = rig.ofType('withdraw').map((e) => e['key']).toList();
    expect(withdrawn, ['first', 'k' * (filler - 29)]);
    expect(rig.inputPaused, isFalse);
  });

  test('Too many reads', () async {
    final opener = TestOpener((inner, _) => TestChunks(inner, gated: true));
    final rig = await rpcRig(
      FakeProvider.steps(const []),
      openResult: opener.call,
    );
    await rig.nextOfType('snapshot');
    final handle = await seedLines(rig, ['one', 'two']);
    for (var i = 1; i <= 4; i++) {
      sendRead(rig, 'p$i', handle);
    }
    await until(() => opener.opened.length == 4);
    for (final source in opener.opened) {
      await source.waiting;
    }

    sendRead(rig, 'p5', handle);
    final refused = await rig.answerTo('p5');
    rig.send({'type': 'interrupt'});
    final interrupted = await rig.answerTo('interrupt');

    expect(refused, {
      'type': 'error',
      'to': 'p5',
      'message': 'busy: too many result reads',
    });
    expect(interrupted['type'], 'reply');
    for (var i = 1; i <= 4; i++) {
      expect(answersTo(rig, 'p$i'), isEmpty);
    }
    expect(opener.opened, hasLength(4));
    for (final source in opener.opened) {
      source.open();
    }
    for (var i = 1; i <= 4; i++) {
      expect((await rig.answerTo('p$i'))['lines'], ['one', 'two']);
    }
  });

  test('Handle not in the tree', () async {
    final opener = TestOpener();
    final rig = await rpcRig(
      FakeProvider.steps(const []),
      openResult: opener.call,
    );
    await rig.nextOfType('snapshot');
    await seedLines(rig, ['held']);

    sendRead(rig, 'q1', 'r/000000000000');

    expect(await rig.answerTo('q1'), {
      'type': 'error',
      'to': 'q1',
      'message': 'unknown result handle',
    });
    expect(opener.opened, isEmpty);
  });

  test('Completed reads remain charged while output stalls', () async {
    late GatedSink sink;
    var open = 0;
    var mostOpen = 0;
    final opener = TestOpener((inner, _) {
      open++;
      if (open > mostOpen) mostOpen = open;
      return _Counted(inner, () => open--);
    });
    final rig = await rpcRig(
      FakeProvider.steps(const []),
      output: (inner) => sink = GatedSink(inner),
      openResult: opener.call,
    );
    await rig.nextOfType('snapshot');
    final handles = [
      for (var i = 0; i < 8; i++)
        await seedLines(rig, [
          String.fromCharCode(0x61 + i) * (60 * 1024 - 4),
        ], callId: 'call-$i'),
    ];
    final held = sink.holdNext();
    rig.answerer.withdraw('hold');
    await held.reached;
    final base = rig.server.pendingReliableBytes;

    for (final group in [
      [0, 1, 2, 3],
      [4, 5, 6, 7],
    ]) {
      for (final i in group) {
        sendRead(rig, 'p$i', handles[i], from: 1, lines: 1);
      }
      await until(
        () =>
            opener.opened.length == group.last + 1 &&
            opener.opened.every((s) => (s as _Counted).finished),
      );
      await pumpEventQueue();
    }

    expect(mostOpen, lessThanOrEqualTo(4));
    expect(rig.server.pendingReliableBytes - base, greaterThan(8 * 60 * 1024));
    expect(rig.server.pendingReliableBytes, lessThan(1024 * 1024));
    held.release();
    for (var i = 0; i < 8; i++) {
      final reply = await rig.answerTo('p$i');
      expect(utf8.encode(jsonEncode(reply['lines'])).length, 60 * 1024);
    }
    for (var i = 0; i < 8; i++) {
      expect(answersTo(rig, 'p$i'), hasLength(1));
    }
    expect(
      rig.ofType('error').where((e) => '${e['message']}'.startsWith('busy')),
      isEmpty,
    );
  });
}

/// A source that tells when it was closed and its close finished.
final class _Counted extends TestChunks {
  _Counted(super.inner, this._closed);

  final void Function() _closed;
  bool finished = false;

  @override
  Future<void> close() async {
    await super.close();
    _closed();
    finished = true;
  }
}
