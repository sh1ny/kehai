import 'package:kehai/kehai.dart';
import 'package:test/test.dart';

import '../support/fake_provider.dart';
import '../support/rpc_support.dart';
import '../support/steering_support.dart';

Map<String, Object?> _outcome(Map<String, Object?> reply) =>
    reply['outcome']! as Map<String, Object?>;

/// Runs request `r1` to its end, holding the flush of the first record that
/// [held] matches, then interrupts and checks the reported states.
Future<void> _interruptDuring(bool Function(String record) held) async {
  late JournalHold hold;
  final rig = await rpcRig(
    FakeProvider.steps([textOnly('done')]),
    hooked: (io) => hold = JournalHolds(io).holdWhen(held),
  );
  await rig.nextOfType('snapshot');
  submitOver(rig, 'r1');
  await hold.reached;

  var seen = rig.events.length;
  rig.send({'type': 'interrupt'});
  expect((await rig.answerTo('interrupt', from: seen))['running'], true);
  rig.send({'type': 'status', 'id': 'r1'});
  expect((await rig.answerTo('r1', from: seen))['state'], 'admitted');

  hold.release();
  await rig.requestSettled('r1');
  seen = rig.events.length;
  rig.send({'type': 'status', 'id': 'r1'});
  final status = await rig.answerTo('r1', from: seen);
  expect(status['state'], 'completed');
  expect(_outcome(status)['state'], 'done');
}

// engine-rpc → Interrupt, answer and status.
void main() {
  test("Interrupt during the end record's flush", () async {
    await _interruptDuring(
      (r) => r.contains('"body/exchanges/') && r.contains('"state":"done"'),
    );
  });

  test("Interrupt during the request completion's flush", () async {
    await _interruptDuring(
      (r) => r.contains('"meta/requests/r1"') && r.contains('"completed"'),
    );
  });

  test('Status after an interrupt before the end record', () async {
    final tool = GatedTool();
    final provider = FakeProvider.steps([callStep('c1'), textOnly('done')]);
    final rig = await rpcRig(provider, tools: {'read': tool});
    await rig.nextOfType('snapshot');
    submitOver(rig, 'r9');
    await tool.started.future;
    final exchange = exchangeOf(rig.writer, 'r9');

    rig.send({'type': 'interrupt'});
    tool.gate.complete();
    expect((await rig.answerTo('interrupt'))['running'], true);
    await rig.requestSettled('r9');
    final seen = rig.events.length;
    rig.send({'type': 'status', 'id': 'r9'});

    final status = await rig.answerTo('r9', from: seen);
    expect(status['state'], 'completed');
    expect(_outcome(status)['state'], 'cancelled');
    expect(
      rig.writer.tree.get(SessionPath.parse('body/exchanges/$exchange')),
      containsPair('state', 'cancelled'),
    );
    expect(provider.requests, hasLength(1), reason: 'r9 is not run again');
  });
}
