import 'package:kehai/kehai.dart';
import 'package:test/test.dart';

import '../support/fake_provider.dart';
import '../support/rpc_support.dart';
import '../support/steering_support.dart';

// engine-rpc → Steer command.
void main() {
  /// A rig whose exchange r1 holds its first call until `tool.gate` opens.
  Future<(RpcRig, GatedTool)> running(List<List<ProviderEvent>> after) async {
    final tool = GatedTool();
    final rig = await rpcRig(
      FakeProvider.steps([callStep('c1'), ...after]),
      tools: {'read': tool},
    );
    await rig.nextOfType('snapshot');
    submitOver(rig, 'r1');
    await tool.started.future;
    return (rig, tool);
  }

  test('Steer reply', () async {
    final (rig, tool) = await running([textOnly('done')]);
    steerOver(
      rig,
      's1',
      'use the fake clock',
      exchange: exchangeOf(rig.writer, 'r1'),
    );

    expect(await rig.answerTo('s1'), {
      'type': 'reply',
      'to': 's1',
      'ok': true,
      'state': 'admitted',
    });
    tool.gate.complete();
    await rig.requestSettled('r1');
  });

  test('Steer for an exchange that stopped', () async {
    final (rig, tool) = await running([textOnly('done')]);
    final exchange = exchangeOf(rig.writer, 'r1');
    // The exchange stops while s3's admission waits for a write permit.
    final holders = GateHolders(rig.runtime.writeGate);
    steerOver(rig, 's3', 'too late', exchange: exchange);
    await rig.writer.apply(
      JournalRecord(
        turn: rig.writer.currentTurn,
        path: 'body/exchanges/$exchange',
        op: Op.merge,
        value: {'state': 'stopped'},
      ),
    );
    holders.releaseAll();

    expect(await rig.answerTo('s3'), {
      'type': 'reply',
      'to': 's3',
      'ok': true,
      'state': 'failed',
      'reason': 'dropped: stale exchange',
    });
    expect(requestOf(rig.writer, 's3'), containsPair('state', 'failed'));
    expect(
      requestOf(rig.writer, 's3'),
      containsPair('reason', 'dropped: stale exchange'),
    );
    tool.gate.complete();
  });

  test('Admission refused by a closed writer', () async {
    final (rig, tool) = await running([textOnly('done')]);
    final exchange = exchangeOf(rig.writer, 'r1');
    steerOver(rig, 's1', 'first', exchange: exchange);
    expect(await rig.answerTo('s1'), containsPair('state', 'admitted'));
    final from = rig.events.length;
    final holders = GateHolders(rig.runtime.writeGate);
    steerOver(rig, 's2', 'second', exchange: exchange);
    final closing = rig.writer.close();
    holders.releaseAll();
    await closing;

    final answer = await rig.answerTo('s2', from: from);
    expect(answer['type'], 'error');
    expect(answer['to'], 's2');
    expect(answer['message'], isA<String>());
    expect(
      rig.events.where((e) => e['to'] == 's1'),
      hasLength(1),
      reason: "s1's reply is unaffected",
    );
    tool.gate.complete();
  });

  test('Over-long steer line', () async {
    final tool = GatedTool();
    final rig = await rpcRig(
      FakeProvider.steps([callStep('c1'), textOnly('done')]),
      tools: {'read': tool},
    );
    await rig.nextOfType('snapshot');
    submitOver(rig, 'r1');
    await tool.started.future;
    final from = rig.events.length;
    final pad = 'x' * (1024 * 1024 + 16);
    rig.sendRaw(
      '{"type":"steer","text":"$pad","exchange":"x","request":"r1","id":"s9"}',
    );

    final error = await rig.nextOfType('error', from: from);
    expect(error['message'], 'line too long (limit 1 MiB)');
    expect(error.containsKey('to'), isFalse);
    expect(requestOf(rig.writer, 's9'), isNull);
    tool.gate.complete();
    await rig.requestSettled('r1');
  });
}
