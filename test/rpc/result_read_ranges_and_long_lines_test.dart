import 'package:test/test.dart';

import '../support/fake_provider.dart';
import '../support/result_read_support.dart';
import '../support/rpc_support.dart';

// engine-rpc → Result read ranges and long lines.
void main() {
  test('Overlong line', () async {
    final rig = await rpcRig(FakeProvider.steps(const []));
    await rig.nextOfType('snapshot');
    final handle = await seedLines(rig, [
      'one',
      'two',
      'a' * (200 * 1024),
      'done',
    ]);

    sendRead(rig, 'p1', handle, from: 3, lines: 2);

    final reply = await rig.answerTo('p1');
    expect(reply['lines'], ['a' * 65532]);
    expect([reply['cut'], reply['from'], reply['last']], [true, 3, 3]);
    expect(encodedLinesSize(reply), 65536);
    sendRead(rig, 'p2', handle, from: 4, lines: 1);
    final next = await rig.answerTo('p2');
    expect(next['lines'], ['done']);
    expect(next['cut'], false);
  });

  test('Line much larger than the cap', () async {
    final opener = TestOpener(
      (inner, _) => TestChunks(EndlessChunks(inner, 50 * 1024 * 1024)),
    );
    final rig = await rpcRig(
      FakeProvider.steps(const []),
      openResult: opener.call,
    );
    await rig.nextOfType('snapshot');
    final handle = await seedLines(rig, ['stand-in']);

    sendRead(rig, 'p1', handle, from: 1, lines: 1);

    final reply = await rig.answerTo('p1');
    expect(reply['cut'], true);
    expect((reply['lines']! as List).single, startsWith('aaaa'));
    expect(opener.opened.single.delivered, lessThanOrEqualTo(128 * 1024));
  });

  test('Invalid range', () async {
    final rig = await rpcRig(FakeProvider.steps(const []));
    await rig.nextOfType('snapshot');
    final handle = await seedLines(rig, ['one']);

    sendRead(rig, 'p1', handle, from: 0);
    sendRead(rig, 'p2', handle, lines: 0);

    for (final id in ['p1', 'p2']) {
      expect(await rig.answerTo(id), {
        'type': 'error',
        'to': id,
        'message': 'invalid range',
      });
    }
  });

  test('Start past the end', () async {
    final rig = await rpcRig(FakeProvider.steps(const []));
    await rig.nextOfType('snapshot');
    final handle = await seedLines(rig, [for (var i = 1; i <= 120; i++) '$i']);

    sendRead(rig, 'p1', handle, from: 200);

    final reply = await rig.answerTo('p1');
    expect(reply['lines'], isEmpty);
    expect(reply['total'], 120);
  });

  test('Invalid range on an empty result', () async {
    final opener = TestOpener();
    final rig = await rpcRig(
      FakeProvider.steps(const []),
      openResult: opener.call,
    );
    await rig.nextOfType('snapshot');
    final handle = await seedLines(rig, const []);

    sendRead(rig, 'p1', handle, from: 0);
    sendRead(rig, 'p2', handle, lines: 0);

    for (final id in ['p1', 'p2']) {
      expect(await rig.answerTo(id), {
        'type': 'error',
        'to': id,
        'message': 'invalid range',
      });
    }
    expect(rig.ofType('reply'), isEmpty, reason: 'no empty page');
    expect(opener.opened, isEmpty);
  });
}
