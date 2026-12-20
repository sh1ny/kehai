import 'package:kehai/kehai.dart';
import 'package:test/test.dart';

import '../support/fake_provider.dart';
import '../support/rpc_support.dart';
import '../support/steering_support.dart';

// engine-rpc → Dismiss command.
void main() {
  void dismissOver(RpcRig rig, String id, String request) =>
      rig.send({'type': 'dismiss', 'id': id, 'request': request});

  int dismissals(SessionWriter w, String id) => journalRecords(w)
      .where(
        (r) =>
            r['path'] == 'meta/requests/$id' &&
            (r['value'] as Map?)?['dismissed'] == true,
      )
      .length;

  test('One id for two targets', () async {
    final rig = await rpcRig(FakeProvider.steps([]));
    await rig.nextOfType('snapshot');
    await seedDroppedSteer(rig.writer, 's1');
    await seedDroppedSteer(rig.writer, 's2');

    dismissOver(rig, 'd1', 's1');
    expect(await rig.answerTo('d1'), {'type': 'reply', 'to': 'd1', 'ok': true});
    final from = rig.events.length;
    dismissOver(rig, 'd1', 's2');
    expect(await rig.answerTo('d1', from: from), {
      'type': 'reply',
      'to': 'd1',
      'ok': true,
    });

    expect(requestOf(rig.writer, 's1'), containsPair('dismissed', true));
    expect(requestOf(rig.writer, 's2'), containsPair('dismissed', true));
    expect(requestOf(rig.writer, 'd1'), isNull);
  });

  test('Retry after a lost reply', () async {
    final first = await rpcRig(FakeProvider.steps([]));
    await first.nextOfType('snapshot');
    await seedDroppedSteer(first.writer, 's1');
    dismissOver(first, 'd2', 's1');
    final session = first.writer.sessionDir;
    await first.finish();
    await first.driver.close();
    await first.runtime.close();
    await first.writer.close();

    final second = await rpcRig(FakeProvider.steps([]), resumeSession: session);
    await second.nextOfType('snapshot');
    final before = journalRecords(second.writer).length;
    final dismissedBefore = requestOf(second.writer, 's1')!['dismissed'];
    dismissOver(second, 'd2', 's1');

    expect(await second.answerTo('d2'), {
      'type': 'reply',
      'to': 'd2',
      'ok': true,
    });
    expect(dismissals(second.writer, 's1'), 1);
    expect(
      journalRecords(second.writer),
      hasLength(dismissedBefore == true ? before : before + 1),
    );
    expect(requestOf(second.writer, 'd2'), isNull);
  });

  test('Dismiss while a turn runs', () async {
    final tool = GatedTool();
    final rig = await rpcRig(
      FakeProvider.steps([callStep('c1'), textOnly('done')]),
      tools: {'read': tool},
    );
    await rig.nextOfType('snapshot');
    await seedDroppedSteer(rig.writer, 's5');
    submitOver(rig, 'r1');
    await tool.started.future;

    dismissOver(rig, 'd5', 's5');

    expect(await rig.answerTo('d5'), {'type': 'reply', 'to': 'd5', 'ok': true});
    expect(rig.driver.busy, isTrue);
    tool.gate.complete();
    await rig.requestSettled('r1');
    expect(requestOf(rig.writer, 'r1'), containsPair('state', 'completed'));
    expect((requestOf(rig.writer, 'r1')!['outcome'] as Map)['state'], 'done');
  });

  group('Dismiss refused while an interrupt is outstanding', () {
    test('the dismiss refusal is written first', () async {
      final tool = GatedTool();
      final rig = await rpcRig(
        FakeProvider.steps([callStep('c1'), textOnly('done')]),
        tools: {'read': tool},
      );
      await rig.nextOfType('snapshot');
      submitOver(rig, 'r1');
      await tool.started.future;
      final from = rig.events.length;
      // The interrupt waits for the gated call, so its reply comes last.
      rig.send({'type': 'interrupt'});
      dismissOver(rig, 'd3', 'r1');
      final refusal = await rig.answerTo('d3', from: from);
      tool.gate.complete();
      final interrupt = await rig.answerTo('interrupt', from: from);

      expect(refusal, {
        'type': 'error',
        'to': 'd3',
        'message': 'not a dropped steer',
      });
      expect(interrupt['type'], 'reply');
      expect(
        rig.events.indexOf(refusal),
        lessThan(rig.events.indexOf(interrupt)),
      );
    });

    test("the interrupt's reply is written first", () async {
      final rig = await rpcRig(FakeProvider.steps([textOnly('done')]));
      await rig.nextOfType('snapshot');
      submitOver(rig, 'r1');
      await rig.requestSettled('r1');
      final from = rig.events.length;
      rig.send({'type': 'interrupt'});
      dismissOver(rig, 'd3', 'r1');
      final interrupt = await rig.answerTo('interrupt', from: from);
      final refusal = await rig.answerTo('d3', from: from);

      expect(interrupt, {
        'type': 'reply',
        'to': 'interrupt',
        'ok': true,
        'running': false,
      });
      expect(refusal, {
        'type': 'error',
        'to': 'd3',
        'message': 'not a dropped steer',
      });
      expect(
        rig.events.indexOf(interrupt),
        lessThan(rig.events.indexOf(refusal)),
      );
    });
  });
}
