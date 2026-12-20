import 'package:kehai/kehai.dart';
import 'package:test/test.dart';

import '../support/steering_support.dart';

// agent-loop → Exchanges and steps.
void main() {
  Map<String, Tool> freeRead() => {'read': GatedTool()..gate.complete()};

  /// A native rig on provider `openai` at a 100,000-token threshold.
  Future<SteerRig> nativeRig(List<List<ProviderEvent>> scripts) async {
    final rig = await SteerRig.create(
      scripts,
      tools: freeRead(),
      config: nativeSettings(),
      providerId: 'openai',
      model: 'gpt-5.5',
    );
    addTearDown(rig.close);
    return rig;
  }

  /// Starts r1 holding request [call] and admits steer s1 while it runs.
  Future<void> steerDuring(SteerRig rig, int call) async {
    rig.provider.hold(call);
    await rig.start('r1', 'go');
    await rig.provider.reached(call);
    expect(await rig.steer('s1', 'also this'), isA<SteerAdmitted>());
    rig.provider.release(call);
  }

  /// Whether [line] is the exchange's `done` end record.
  bool endRecord(String line) =>
      line.contains('"body/exchanges/') && line.contains('"done"');

  test('Interrupt after the end record is queued', () async {
    final rig = await SteerRig.create([textOnly('one')]);
    addTearDown(rig.close);
    final hold = rig.holds.holdWhen(endRecord);

    await rig.start('r1', 'go');
    await hold.reached;
    await rig.driver.interrupt();
    hold.release();
    final result = await rig.admitted.done;

    expect(result.state, 'done');
    expect(rig.exchange['state'], 'done');
    expect(rig.req('r1'), containsPair('state', 'completed'));
    expect((rig.req('r1')!['outcome']! as Map)['state'], 'done');
  });

  test('Prompt while an exchange runs', () async {
    final rig = await SteerRig.create([textOnly('one')]);
    addTearDown(rig.close);
    rig.provider.hold(0);
    await rig.start('r1', 'go');
    await rig.provider.reached(0);

    final second = await rig.driver.submit(
      id: 'r2',
      text: 'again',
      turn: rig.writer.currentTurn,
    );

    expect(second, isA<SubmitBusy>());
    expect(rig.req('r2'), isNull);
    rig.provider.release(0);
    expect((await rig.admitted.done).state, 'done');
  });

  test('Duplicate submit while its exchange runs', () async {
    final rig = await SteerRig.create([textOnly('one'), textOnly('two')]);
    addTearDown(rig.close);
    rig.provider.hold(0);
    final turn = rig.writer.currentTurn;
    await rig.start('r1', 'go');
    await rig.provider.reached(0);
    final admissions = journalRecords(rig.writer)
        .where((r) => r['path'] == 'meta/requests/r1')
        .length;

    final again = await rig.driver.submit(id: 'r1', text: 'go', turn: turn);

    expect(again, isA<SubmitDuplicate>());
    expect((again as SubmitDuplicate).state, 'admitted');
    expect(
      journalRecords(rig.writer)
          .where((r) => r['path'] == 'meta/requests/r1')
          .length,
      admissions,
    );
    rig.provider.release(0);
    await rig.admitted.done;
    expect(
      (rig.writer.tree.get(SessionPath.parse('body/exchanges'))! as Map).length,
      1,
    );
    expect(rig.provider.requests, hasLength(1));
  });

  test('Steer queued when the model answers', () async {
    final rig = await SteerRig.create([textOnly('one'), textOnly('two')]);
    addTearDown(rig.close);
    await steerDuring(rig, 0);

    final result = await rig.admitted.done;

    expect(result.state, 'done');
    expect(rig.steps, hasLength(2));
    expect(rig.steeredTexts, [
      ['also this'],
    ]);
    expect(rig.stepAt(rig.writer.currentTurn - 1), isNotNull);
  });

  test('Steer queued at a native-compaction stop', () async {
    final rig = await nativeRig([
      [const TextDelta('one'), const Usage(input: 120000, output: 10), endTurn],
      textOnly('never sent'),
    ]);
    await steerDuring(rig, 0);

    final result = await rig.admitted.done;

    expect(rig.steps, hasLength(1));
    expect(result.state, 'stopped');
    expect(rig.req('s1'), containsPair('state', 'failed'));
    expect(rig.req('s1'), containsPair('reason', 'dropped: stopped'));
  });

  test('Tool round at the step limit', () async {
    final rig = await SteerRig.create([
      for (var i = 1; i <= maxSteps; i++) callStep('c$i'),
      textOnly('never sent'),
    ], tools: freeRead());
    addTearDown(rig.close);
    await steerDuring(rig, maxSteps - 1);

    final result = await rig.admitted.done;

    expect(callSettled(rig.writer, 'c$maxSteps'), isTrue);
    expect(rig.provider.requests, hasLength(maxSteps));
    expect(result.state, 'stopped');
    expect(result.reason, 'step limit (200)');
    expect(rig.req('s1'), containsPair('reason', 'dropped: step limit'));
    expect(rig.steps.where((s) => s.value.containsKey('steers')), isEmpty);
  }, timeout: const Timeout(Duration(minutes: 5)));

  test('Tool round at a native-compaction stop', () async {
    final rig = await nativeRig([
      [readCall('c1'), const Usage(input: 120000, output: 10), toolUse],
      textOnly('never sent'),
    ]);
    await steerDuring(rig, 0);

    final result = await rig.admitted.done;

    expect(callSettled(rig.writer, 'c1'), isTrue);
    expect(rig.provider.requests, hasLength(1));
    expect(result.state, 'stopped');
    expect(result.reason, startsWith('native compaction stopped: '));
    expect(rig.req('s1'), containsPair('reason', 'dropped: stopped'));
  });

  test('Native-compaction stop on the last allowed step', () async {
    final rig = await nativeRig([
      for (var i = 1; i < maxSteps; i++) callStep('c$i'),
      [readCall('c$maxSteps'), const Usage(input: 120000, output: 10), toolUse],
      textOnly('never sent'),
    ]);
    await steerDuring(rig, maxSteps - 1);

    final result = await rig.admitted.done;

    expect(callSettled(rig.writer, 'c$maxSteps'), isTrue);
    expect(rig.provider.requests, hasLength(maxSteps));
    expect(result.state, 'stopped');
    expect(result.reason, startsWith('native compaction stopped: '));
    expect(result.reason, isNot(contains('step limit')));
    expect(rig.req('s1'), containsPair('reason', 'dropped: stopped'));
  }, timeout: const Timeout(Duration(minutes: 5)));

  test('Calibration step with a new boundary and a tool call', () async {
    final rig = await nativeRig([
      [
        CompactionItem(compactionItem('A'), outputIndex: 0),
        const TextDelta('zero'),
        const Usage(input: 1000, output: 10),
        endTurn,
      ],
      [
        CompactionItem(compactionItem('B'), outputIndex: 0),
        readCall('c1'),
        toolUse,
      ],
      // The follow-up is itself a calibration step: it reports usage.
      [const TextDelta('after'), const Usage(input: 2000, output: 10), endTurn],
    ]);
    await (await rig.start('r0', 'zero')).done;
    rig.provider.hold(1);
    await rig.start('r1', 'go');
    await rig.provider.reached(1);
    expect(await rig.steer('s1', 'also this'), isA<SteerAdmitted>());
    rig.provider.release(1);

    final result = await rig.admitted.done;

    expect(result.state, 'done');
    final calibration = rig.steps[1].value;
    expect((calibration['context']! as Map)['calibration'], isTrue);
    expect(calibration, isNot(contains('nativeStop')));
    final next = describe(rig.provider.requests[2]);
    expect(next.first, 'compaction:B');
    expect(next, isNot(contains('compaction:A')));
    expect(next, contains('user:also this'));
    expect(rig.steps.last.value['steers'], [
      {'request': 's1', 'text': 'also this'},
    ]);
  });
}
