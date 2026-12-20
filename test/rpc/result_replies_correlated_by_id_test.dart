import 'package:test/test.dart';

import '../support/fake_provider.dart';
import '../support/gated_sink.dart';
import '../support/result_read_support.dart';
import '../support/rpc_support.dart';

const _malformed =
    'malformed result: id must be 1-128 characters of A-Z a-z 0-9 _ . : -';

List<String> _lines(String tag, int count) => [
  for (var i = 1; i <= count; i++) '$tag line $i',
];

// engine-rpc → Result replies correlated by id.
void main() {
  test('Same range on different handles', () async {
    final rig = await rpcRig(FakeProvider.steps(const []));
    await rig.nextOfType('snapshot');
    final h1 = await seedLines(rig, _lines('h1', 40));
    final h2 = await seedLines(rig, _lines('h2', 40), callId: 'call-2');

    sendRead(rig, 'r7', h1);
    sendRead(rig, 'r8', h2);

    final r7 = await rig.answerTo('r7');
    final r8 = await rig.answerTo('r8');
    expect(r7['lines'], _lines('h1', 40));
    expect(r8['lines'], _lines('h2', 40));
    expect([r7['from'], r7['last']], [1, 40]);
    expect([r8['from'], r8['last']], [1, 40]);
  });

  test('Longest accepted id', () async {
    final rig = await rpcRig(FakeProvider.steps(const []));
    await rig.nextOfType('snapshot');
    final handle = await seedLines(rig, _lines('h', 3));
    final id = 'A-z_0.9:' * 16;
    expect(id, hasLength(128));

    sendRead(rig, id, handle);

    final reply = await rig.answerTo(id);
    expect(reply['type'], 'reply');
    expect(reply['lines'], _lines('h', 3));
    final rest = Map.of(reply)..remove('lines');
    expect(wireSize(rest), lessThan(384));
  });

  test('Overlong id', () async {
    final opener = TestOpener();
    final rig = await rpcRig(
      FakeProvider.steps(const []),
      openResult: opener.call,
    );
    await rig.nextOfType('snapshot');
    final handle = await seedLines(rig, _lines('h', 3));
    final id = 'q' * 300;

    sendRead(rig, id, handle);

    final refusal = await rig.nextOfType('error');
    expect(refusal['message'], _malformed);
    expect(refusal.containsKey('to'), isFalse);
    expect(refusal.toString(), isNot(contains('q' * 129)));
    expect(opener.opened, isEmpty, reason: 'no file read');
  });

  test('Two reads ending at the same line', () async {
    final opener = TestOpener(
      (inner, index) => TestChunks(inner, gated: index == 0),
    );
    final rig = await rpcRig(
      FakeProvider.steps(const []),
      openResult: opener.call,
    );
    await rig.nextOfType('snapshot');
    final h1 = await seedLines(rig, _lines('h1', 50));
    final h2 = await seedLines(rig, _lines('h2', 45), callId: 'call-2');

    sendRead(rig, 'p1', h1);
    await until(() => opener.opened.isNotEmpty);
    await opener.opened.first.waiting;
    sendRead(rig, 'p2', h2);
    final p2 = await rig.answerTo('p2');
    expect(answersTo(rig, 'p1'), isEmpty, reason: "p2's reply arrives first");
    opener.opened.first.open();
    final p1 = await rig.answerTo('p1');

    expect(p2['last'], 40);
    expect(p1['last'], 40);
    expect(p2['lines'], _lines('h2', 40));
    expect(p1['lines'], _lines('h1', 40));
    expect(rig.events.indexOf(p2), lessThan(rig.events.indexOf(p1)));
  });
}
