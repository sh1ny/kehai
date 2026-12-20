import 'package:kehai/kehai.dart';
import 'package:test/test.dart';

import '../../support/loop_support.dart';
import '../../support/session_support.dart';
import '../../support/steering_support.dart';

// turn-steering → A rewind leaves nothing running.
void main() {
  List<String> running(SessionWriter w) => [
    for (final kind in ['steps', 'exchanges'])
      if (w.tree.get(SessionPath.parse('body/$kind'))
          case final Map<String, Object?> nodes)
        for (final MapEntry(:key, :value) in nodes.entries)
          if (value case {'state': 'running'}) key,
  ];

  Object? node(SessionWriter w, String path) =>
      w.tree.get(SessionPath.parse(path));

  /// r0 at turn 1; r1 runs step 2 with call c1 and ends `done` at turn 3.
  Future<SteerRig> callThenAnswer() async {
    final tool = GatedTool()..gate.complete();
    final rig = await SteerRig.create(
      [textOnly('zero'), callStep('c1'), textOnly('answer'), textOnly('next')],
      tools: {'read': tool},
    );
    addTearDown(rig.close);
    await (await rig.start('r0', 'zero')).done;
    await (await rig.start('r1', 'go')).done;
    expect(rig.writer.currentTurn, 3);
    return rig;
  }

  test('Rewind between two steps of an exchange', () async {
    final rig = await callThenAnswer();
    final step = node(rig.writer, 'body/steps/s-00000002');
    final before = journalRecords(rig.writer).length;

    await rig.writer.rewind(2);

    final added = journalRecords(rig.writer).sublist(before);
    expect(added, hasLength(2));
    expect(added[0]['op'], 'rewind');
    expect(added[1]['path'], 'body/exchanges/x-00000002');
    expect(added[1]['value'], {
      'state': 'cancelled',
      'reason': 'rewound',
      'last': 2,
    });
    expect(node(rig.writer, 'body/steps/s-00000002'), step);
    expect(running(rig.writer), isEmpty);
    await (await rig.start('r2', 'next')).done;
    final items = describe(rig.provider.requests.last);
    expect(items, containsAll(['call:c1', 'output:c1']));
  });

  test('Rewind restores a step cut by compaction', () async {
    final tool = GatedTool()..gate.complete();
    final rig = await SteerRig.create(
      [
        [
          readAt('c1', 0),
          CompactionItem(compactionItem('A'), outputIndex: 1),
          toolUse,
        ],
        textOnly('answer'),
        textOnly('next'),
      ],
      tools: {'read': tool},
      config: nativeSettings(),
      providerId: 'openai',
      model: 'gpt-5.5',
      estimate: 5000,
    );
    addTearDown(rig.close);
    await (await rig.start('r1', 'go')).done;
    final step = node(rig.writer, 'body/steps/s-00000001');
    final calls = node(rig.writer, 'body/calls');

    await rig.writer.rewind(1);

    expect(node(rig.writer, 'body/steps/s-00000001'), step);
    expect(node(rig.writer, 'body/calls'), calls);
    await (await rig.start('r2', 'next')).done;
    final items = describe(rig.provider.requests.last);
    expect(items, contains('compaction:A'));
    expect(items, isNot(contains('call:c1')));
    expect(items, isNot(contains('output:c1')));
  });

  /// x-00000001 ran step 1 (turn 1) and step 2 (turn 2), still running at
  /// the end of turn 2, and ended at turn 3.
  Future<void> seedRunningStep(SessionWriter w) async {
    await seedExchange(w, 1, 'go', state: 'running');
    await seedStep(w, 1, exchange: 1, output: [textEntry('one')]);
    await seedStep(w, 2, exchange: 1, state: 'running');
    await w.apply(
      rec(3, 'body/steps/s-00000002', Op.merge, {'state': 'completed'}),
    );
    await w.apply(
      rec(3, 'body/exchanges/x-00000001', Op.merge, {
        'state': 'done',
        'last': 3,
      }),
    );
  }

  test('Restored running step', () async {
    final rig = await SteerRig.create([]);
    addTearDown(rig.close);
    await seedRunningStep(rig.writer);
    final first = node(rig.writer, 'body/steps/s-00000001');

    await rig.writer.rewind(2);

    for (final path in ['body/steps/s-00000002', 'body/exchanges/x-00000001']) {
      expect(node(rig.writer, path), containsPair('state', 'cancelled'));
      expect(node(rig.writer, path), containsPair('reason', 'rewound'));
    }
    expect(node(rig.writer, 'body/steps/s-00000001'), first);
  });

  test('Second rewind and a submit afterwards', () async {
    final rig = await SteerRig.create([textOnly('fresh')]);
    addTearDown(rig.close);
    await seedRunningStep(rig.writer);
    await rig.writer.rewind(2);

    await rig.writer.rewind(1);

    rig.provider.hold(0);
    await rig.start('r9', 'fresh');
    await rig.provider.reached(0);
    expect(running(rig.writer), ['s-00000002', rig.admitted.exchange]);
    expect(rig.exchange, containsPair('request', 'r9'));
    rig.provider.release(0);
    await rig.admitted.done;
  });

  test('Failure after the rewind record', () async {
    final rig = await callThenAnswer();
    rig.holds.failWhen = (l) => l.contains('"rewound"');

    await expectLater(rig.writer.rewind(2), throwsA(anything));

    await rig.close();
    final next = await SteerRig.create([], root: rig.root, reopen: true);
    addTearDown(next.close);
    await next.driver.finalizeUnfinished();
    final exchange = node(next.writer, 'body/exchanges/x-00000002');
    expect(exchange, containsPair('state', 'cancelled'));
    expect(exchange, containsPair('reason', 'interrupted'));
    expect(
      node(next.writer, 'body/steps/s-00000002'),
      containsPair('state', 'completed'),
    );
  });
}
