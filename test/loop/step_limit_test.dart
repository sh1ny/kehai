import 'package:kehai/kehai.dart';
import 'package:test/test.dart';

import '../support/steering_support.dart';

// agent-loop → Step limit.
void main() {
  Map<String, Tool> freeRead() => {'read': GatedTool()..gate.complete()};

  /// 200 tool steps, the last one [last], then one script never sent.
  List<List<ProviderEvent>> runaway({List<ProviderEvent>? last}) => [
    for (var i = 1; i < maxSteps; i++) callStep('c$i'),
    last ?? callStep('c$maxSteps'),
    textOnly('never sent'),
  ];

  test('Runaway loop', () async {
    final rig = await SteerRig.create(runaway(), tools: freeRead());
    addTearDown(rig.close);

    await rig.start('r1', 'loop');
    final result = await rig.admitted.done;

    expect(result.state, 'stopped');
    expect(result.reason, 'step limit (200)');
    expect(rig.steps, hasLength(maxSteps));
    expect(rig.provider.requests, hasLength(maxSteps));
    expect(callSettled(rig.writer, 'c$maxSteps'), isTrue);
  }, timeout: const Timeout(Duration(minutes: 5)));

  test('Native-compaction stop on the 200th step', () async {
    final rig = await SteerRig.create(
      runaway(
        last: [
          readCall('c$maxSteps'),
          const Usage(input: 120000, output: 10),
          toolUse,
        ],
      ),
      tools: freeRead(),
      config: nativeSettings(),
      providerId: 'openai',
      model: 'gpt-5.5',
    );
    addTearDown(rig.close);
    rig.provider.hold(maxSteps - 1);

    await rig.start('r1', 'loop');
    await rig.provider.reached(maxSteps - 1);
    expect(await rig.steer('s1', 'late'), isA<SteerAdmitted>());
    rig.provider.release(maxSteps - 1);
    final result = await rig.admitted.done;

    expect(result.state, 'stopped');
    expect(result.reason, startsWith('native compaction stopped: '));
    expect(result.reason, isNot(contains('step limit')));
    expect(callSettled(rig.writer, 'c$maxSteps'), isTrue);
    expect(rig.req('s1'), containsPair('state', 'failed'));
    expect(rig.req('s1'), containsPair('reason', 'dropped: stopped'));
    expect(rig.provider.requests, hasLength(maxSteps));
  }, timeout: const Timeout(Duration(minutes: 5)));

  test('Retry on the last allowed step', () async {
    final scripts = runaway();
    scripts.insert(maxSteps - 1, [
      Failed(
        ProviderFailure(
          kind: ProviderFailureKind.rateLimited,
          message: 'slow down',
          status: 429,
          retryAfter: const Duration(seconds: 3),
        ),
      ),
    ]);
    final rig = await SteerRig.create(scripts, tools: freeRead());
    addTearDown(rig.close);

    await rig.start('r1', 'loop');
    final result = await rig.admitted.done;

    expect(rig.waits, [const Duration(seconds: 3)]);
    expect(rig.steps, hasLength(maxSteps));
    expect(rig.steps.last.value['attempts'], 2);
    expect(rig.provider.requests, hasLength(maxSteps + 1));
    expect(callSettled(rig.writer, 'c$maxSteps'), isTrue);
    expect(result.state, 'stopped');
    expect(result.reason, 'step limit (200)');
  }, timeout: const Timeout(Duration(minutes: 5)));
}
