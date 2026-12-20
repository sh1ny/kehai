import 'package:kehai/kehai.dart';
import 'package:test/test.dart';

import '../../support/fake_provider.dart';
import '../../support/loop_support.dart';
import '../../support/rpc_support.dart';
import '../../support/session_support.dart';
import '../../support/steering_support.dart';

// turn-steering → Dropped steers stay visible until dismissed.
void main() {
  /// A session where s5 was admitted when the engine died.
  Future<SessionWriter> diedWithSteer() async {
    final w = await createWriter(await tempDir());
    await seedExchange(w, 1, 'go', state: 'running');
    await w.admit('s5', 'fp-s5', details: steerDetails('x-00000001'));
    return w;
  }

  Map<String, Object?>? snapshotRequest(
    Map<String, Object?> snapshot,
    String id,
  ) {
    final tree = snapshot['tree']! as Map<String, Object?>;
    final meta = tree['meta']! as Map<String, Object?>;
    return (meta['requests']! as Map<String, Object?>)[id]
        as Map<String, Object?>?;
  }

  test('Start fails before hello', () async {
    final w = await diedWithSteer();
    final dir = w.sessionDir;
    await w.close();
    // The restart that drops s5 opens the session, then fails before hello.
    final failed = await SessionWriter.open(dir);
    await failed.close();

    final rig = await rpcRig(FakeProvider.steps([]), resumeSession: dir);
    final snapshot = await rig.nextOfType('snapshot');

    final s5 = snapshotRequest(snapshot, 's5')!;
    expect(s5['state'], 'failed');
    expect(s5['reason'], 'dropped: interrupted');
    expect(s5, isNot(contains('dismissed')));
  });

  test('Dismissed steer', () async {
    final w = await diedWithSteer();
    final dir = w.sessionDir;
    await w.close();
    final first = await rpcRig(FakeProvider.steps([]), resumeSession: dir);
    await first.nextOfType('snapshot');
    first.send({'type': 'dismiss', 'id': 'd1', 'request': 's5'});
    expect(await first.answerTo('d1'), {
      'type': 'reply',
      'to': 'd1',
      'ok': true,
    });
    await first.finish();
    await first.driver.close();
    await first.runtime.close();
    await first.writer.close();

    final second = await rpcRig(FakeProvider.steps([]), resumeSession: dir);
    final snapshot = await second.nextOfType('snapshot');
    expect(snapshotRequest(snapshot, 's5'), containsPair('dismissed', true));
    second.send({'type': 'dismiss', 'id': 'd2', 'request': 's5'});

    expect(await second.answerTo('d2'), {
      'type': 'reply',
      'to': 'd2',
      'ok': true,
    });
    expect(requestOf(second.writer, 's5'), containsPair('dismissed', true));
  });

  test('Dismiss of another request', () async {
    final rig = await rpcRig(FakeProvider.steps([textOnly('done')]));
    await rig.nextOfType('snapshot');
    submitOver(rig, 'r1');
    await rig.requestSettled('r1');
    final length = journalOf(rig.writer.sessionDir).lengthSync();

    rig.send({'type': 'dismiss', 'id': 'd1', 'request': 'r1'});

    expect(await rig.answerTo('d1'), {
      'type': 'error',
      'to': 'd1',
      'message': 'not a dropped steer',
    });
    expect(journalOf(rig.writer.sessionDir).lengthSync(), length);
  });
}
