import 'package:kehai/kehai.dart';
import 'package:test/test.dart';

import '../../support/steering_support.dart';

// turn-steering → Steer keeps the exchange going.
void main() {
  /// Runs r1 on [scripts], admitting steer s1 while request [at] is held.
  Future<SteerRig> steerDuring(
    List<List<ProviderEvent>> scripts, {
    int at = 0,
    UserConfig config = const UserConfig(),
    String providerId = 'fake',
    String model = 'm1',
    Map<String, Tool> tools = const {},
    Future<void> Function(SteerRig rig)? before,
  }) async {
    final rig = await SteerRig.create(
      scripts,
      config: config,
      providerId: providerId,
      model: model,
      estimate: providerId == 'openai' ? 5000 : null,
      tools: tools,
    );
    addTearDown(rig.close);
    await before?.call(rig);
    rig.provider.hold(at);
    await rig.start('r1', 'go');
    await rig.provider.reached(at);
    expect(await rig.steer('s1', 'use the fake clock'), isA<SteerAdmitted>());
    rig.provider.release(at);
    return rig;
  }

  test('Compaction expected but missing', () async {
    final rig = await steerDuring(
      [
        [const TextDelta('answer'), const Usage(input: 100000), endTurn],
      ],
      config: nativeSettings(),
      providerId: 'openai',
      model: 'gpt-5.5',
    );

    final result = await rig.admitted.done;

    expect(rig.steps, hasLength(1));
    expect(result.state, 'stopped');
    expect(result.reason, contains('no compaction item at threshold'));
    expect(rig.req('s1'), containsPair('state', 'failed'));
    expect(rig.req('s1'), containsPair('reason', 'dropped: stopped'));
  });

  test('Calibration usage missing', () async {
    final rig = await steerDuring(
      [
        [CompactionItem(compactionItem('A'), outputIndex: 0), endTurn],
        [const TextDelta('answer'), endTurn],
      ],
      at: 1,
      config: nativeSettings(),
      providerId: 'openai',
      model: 'gpt-5.5',
      before: (rig) async => (await rig.start('r0', 'first')).done,
    );

    final result = await rig.admitted.done;

    expect(rig.steps, hasLength(2));
    expect(result.state, 'stopped');
    expect(result.reason, contains('calibration usage unavailable'));
    expect(rig.req('s1'), containsPair('reason', 'dropped: stopped'));
  });

  test('Collision at the end decision', () async {
    final rig = await SteerRig.create([
      textOnly('first answer'),
      textOnly('done'),
    ]);
    addTearDown(rig.close);
    rig.provider.hold(0);
    final held = rig.holds.holdWhen((l) => l.contains('"meta/requests/s8"'));
    await rig.start('r1', 'go');
    await rig.provider.reached(0);
    // Both reserve before the first admission commits.
    final first = rig.steer('s8', 'first text');
    await held.reached;
    final second = rig.steer('s8', 'second text');
    rig.provider.release(0);
    held.release();

    expect(await first, isA<SteerAdmitted>());
    expect(await second, isA<SteerCollision>());
    final result = await rig.admitted.done;
    expect(rig.steeredTexts, [
      ['first text'],
    ]);
    expect(result.state, 'done');
  });

  test('Final answer with a queued steer', () async {
    final rig = await steerDuring([
      textOnly('first answer'),
      textOnly('second answer'),
    ]);

    final result = await rig.admitted.done;

    expect(rig.steps, hasLength(2));
    expect(rig.stepAt(2)!['steers'], [
      {'request': 's1', 'text': 'use the fake clock'},
    ]);
    expect(result.state, 'done');
  });

  test('Steer just before the end decision', () async {
    final rig = await SteerRig.create([
      textOnly('first answer'),
      textOnly('second answer'),
    ]);
    addTearDown(rig.close);
    rig.beforeStepCommit = (turn) async {
      if (turn != 1) return;
      expect(await rig.steer('s8', 'late but in time'), isA<SteerAdmitted>());
    };
    await rig.start('r1', 'go');

    final result = await rig.admitted.done;

    expect(rig.stepAt(2)!['steers'], [
      {'request': 's8', 'text': 'late but in time'},
    ]);
    expect(result.state, 'done');
  });

  test('Step limit reached', () async {
    final tool = GatedTool()..gate.complete();
    final rig = await steerDuring(
      [for (var i = 0; i < maxSteps; i++) callStep('c$i')],
      at: maxSteps - 1,
      tools: {'read': tool},
    );

    final result = await rig.admitted.done;

    expect(result.state, 'stopped');
    expect(result.reason, 'step limit ($maxSteps)');
    expect(rig.req('s1'), containsPair('reason', 'dropped: step limit'));
    // Two hundred real steps: the generous hang guard the other step-limit
    // tests use, not a timing assertion.
  }, timeout: const Timeout(Duration(minutes: 5)));
}
