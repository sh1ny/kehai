import 'package:test/test.dart';

import '../support/fake_provider.dart';
import '../support/result_read_support.dart';
import '../support/rpc_support.dart';

const _byteCap = 65536;

Future<RpcRig> _rig() async {
  final rig = await rpcRig(FakeProvider.steps(const []));
  await rig.nextOfType('snapshot');
  return rig;
}

// engine-rpc → Result read limits.
void main() {
  test('Tail longer than the result', () async {
    final rig = await _rig();
    final handle = await seedLines(rig, ['one', 'two']);

    sendRead(rig, 'p1', handle, from: -4, lines: 4);

    final reply = await rig.answerTo('p1');
    expect(reply['lines'], ['one', 'two']);
    expect([reply['from'], reply['last'], reply['total']], [1, 2, 2]);
  });

  test('Byte cap', () async {
    final rig = await _rig();
    final line = 'a' * 220;
    final handle = await seedLines(rig, List.filled(400, line));

    sendRead(rig, 'p1', handle, from: 1, lines: 400);

    final reply = await rig.answerTo('p1');
    expect(reply['lines'], List.filled(293, line));
    expect(reply['from'], 1);
    expect(reply['last'], 293);
    expect(reply['total'], 400);
    expect(reply['cut'], false);
    expect(encodedLinesSize(reply), 65340);
    // Line 294 adds a comma and its 222 encoded bytes.
    expect(65340 + 1 + 222, greaterThan(_byteCap));

    sendRead(rig, 'p2', handle, from: 294, lines: 400);
    final next = await rig.answerTo('p2');
    expect(next['from'], 294);
    expect(next['last'], 400);
  });

  test('Escaping counts', () async {
    final rig = await _rig();
    final line = '\u0001' * 1000;
    final handle = await seedLines(rig, List.filled(100, line));

    sendRead(rig, 'p1', handle, from: 1, lines: 100);

    final reply = await rig.answerTo('p1');
    expect(encodedLinesSize(reply), lessThanOrEqualTo(_byteCap));
    // Each line encodes to 6,002 bytes: ten fit, eleven do not.
    expect(reply['last'], 10);
    expect(reply['cut'], false);
  });

  test('Empty result', () async {
    final rig = await _rig();
    final handle = await seedLines(rig, const []);
    for (final (id, from, lines) in [
      ('p1', 1, 40),
      ('p2', -3, 3),
      ('p3', 9, 1),
    ]) {
      sendRead(rig, id, handle, from: from, lines: lines);
      final reply = await rig.answerTo(id);
      expect(reply['lines'], isEmpty);
      expect(reply['total'], 0);
    }
  });

  test('Clamped tail exceeds one reply', () async {
    final rig = await _rig();
    final first = 'b' * (40 * 1024);
    final second = 'c' * (40 * 1024);
    final handle = await seedLines(rig, [first, second]);

    sendRead(rig, 'p1', handle, from: -4, lines: 4);
    final reply = await rig.answerTo('p1');
    expect(reply['lines'], [first]);
    expect([reply['from'], reply['last'], reply['total']], [1, 1, 2]);
    expect(reply['cut'], false);

    sendRead(rig, 'p2', handle, from: 2, lines: 1);
    final next = await rig.answerTo('p2');
    expect(next['lines'], [second]);
    expect(next['last'], 2);
    expect(next['cut'], false);
  });
}
