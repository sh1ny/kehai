import 'dart:convert';
import 'dart:io';

import 'package:kehai/kehai.dart';
import 'package:test/test.dart';

import '../../support/session_support.dart';
import '../../support/steering_support.dart';

// turn-steering → Steers attached only when the request fits.
void main() {
  // 700 KiB of history and a 400 KiB steer pass 1 MiB together.
  final history = 'h' * (700 * 1024);
  final large = 's' * (400 * 1024);
  const bodyGuard =
      'dropped: request too large (serialized request exceeds 1 MiB)';

  /// Starts r1 holding request 0 of [scripts], admits each of [steers] while
  /// it runs, then lets it go on.
  Future<SteerRig> steered(
    List<List<ProviderEvent>> scripts,
    List<String> steers, {
    Map<String, Tool> tools = const {},
    UserConfig config = const UserConfig(),
    String providerId = 'fake',
    String model = 'm1',
    int? contextWindow,
    int Function(ModelRequest request)? estimator,
    bool release = true,
  }) async {
    final rig = await SteerRig.create(
      scripts,
      tools: tools,
      config: config,
      providerId: providerId,
      model: model,
      contextWindow: contextWindow,
    );
    addTearDown(rig.close);
    rig.provider.estimator = estimator;
    rig.provider.hold(0);
    await rig.start('r1', 'go');
    await rig.provider.reached(0);
    for (var i = 0; i < steers.length; i++) {
      expect(await rig.steer('s${i + 1}', steers[i]), isA<SteerAdmitted>());
    }
    if (release) rig.provider.release(0);
    return rig;
  }

  List<ProviderEvent> bigAnswer() => [TextDelta(history), endTurn];
  List<ProviderEvent> bigCall(String id) => [
    TextDelta(history),
    readCall(id),
    toolUse,
  ];
  Map<String, Tool> freeRead() => {'read': GatedTool()..gate.complete()};

  test('Body limit', () async {
    final rig = await steered([bigAnswer()], [large]);

    final result = await rig.admitted.done;

    expect(rig.steps, hasLength(1));
    expect(rig.provider.requests, hasLength(1));
    expect(rig.req('s1'), containsPair('state', 'failed'));
    expect(rig.req('s1'), containsPair('reason', bodyGuard));
    expect(result.state, 'done');
  });

  test('Steer admitted during a passing build', () async {
    final rig = await steered(
      [callStep('c1'), textOnly('two'), textOnly('three')],
      ['first'],
      tools: freeRead(),
      release: false,
    );
    rig.onCaptured = () async {
      rig.onCaptured = null;
      expect(await rig.steer('s2', 'second'), isA<SteerAdmitted>());
    };
    rig.provider.release(0);

    expect((await rig.admitted.done).state, 'done');
    expect(rig.steeredTexts, [
      ['first'],
      ['second'],
    ]);
    expect(rig.stepAt(3)!['steers'], [
      {'request': 's2', 'text': 'second'},
    ]);
  });

  test('Steer admitted during a failing build', () async {
    final rig = await steered([bigAnswer()], [large], release: false);
    var builds = 0;
    rig.onCaptured = () async {
      builds++;
      expect(await rig.steer('s2', 'second'), isA<SteerAdmitted>());
    };
    rig.provider.release(0);

    final result = await rig.admitted.done;

    expect(rig.req('s1'), containsPair('reason', bodyGuard));
    expect(rig.req('s2'), containsPair('reason', 'dropped: exchange ended'));
    expect(builds, 1);
    expect(rig.steps, hasLength(1));
    expect(result.state, 'done');
  });

  test('Steer admitted during a failing build before a follow-up', () async {
    final rig = await steered(
      [bigCall('c1'), textOnly('two'), textOnly('three')],
      [large],
      tools: freeRead(),
      release: false,
    );
    rig.onCaptured = () async {
      rig.onCaptured = null;
      expect(await rig.steer('s2', 'second'), isA<SteerAdmitted>());
    };
    rig.provider.release(0);

    expect((await rig.admitted.done).state, 'done');
    expect(rig.req('s1'), containsPair('reason', bodyGuard));
    expect(rig.stepAt(2), isNot(contains('steers')));
    expect(rig.stepAt(3)!['steers'], [
      {'request': 's2', 'text': 'second'},
    ]);
  });

  /// Makes the next estimate, inside the steered build's accounting, throw
  /// the composition error a non-converging accounting raises.
  void failAccounting(SteerRig rig, {bool interrupt = false}) {
    rig.onCaptured = () async {
      rig.onCaptured = null;
      if (interrupt) await rig.driver.interrupt();
      rig.provider.estimator = (_) {
        rig.provider.estimator = null;
        throw const SensoriumCompositionError(
          code: 'accounting',
          message:
              'Sensorium context accounting did not converge within 8 passes.',
        );
      };
    };
  }

  List<String> admittedSteers(SteerRig rig) => [
    for (final MapEntry(:key, :value)
        in (rig.writer.tree.get(SessionPath.parse('meta/requests'))!
                as Map<String, Object?>)
            .entries)
      if (value case {'state': 'admitted', 'details': {'kind': 'steer'}}) key,
  ];

  test('Build throws', () async {
    final rig = await steered([textOnly('one')], ['first'], release: false);
    failAccounting(rig);
    rig.provider.release(0);

    final result = await rig.admitted.done;

    expect(rig.steps, hasLength(2));
    expect(rig.stepAt(2)!['state'], 'failed');
    expect(rig.stepAt(2), isNot(contains('steers')));
    expect(result.state, 'stopped');
    expect(result.reason, contains('did not converge'));
    expect(rig.req('s1'), containsPair('reason', 'dropped: stopped'));
    expect(rig.provider.requests, hasLength(1));
    expect(admittedSteers(rig), isEmpty);
  });

  test('Interrupt while the build throws', () async {
    final rig = await steered([textOnly('one')], ['first'], release: false);
    failAccounting(rig, interrupt: true);
    rig.provider.release(0);

    final result = await rig.admitted.done;

    expect(result.state, 'cancelled');
    expect(rig.req('s1'), containsPair('reason', 'dropped: cancelled'));
    expect(rig.provider.requests, hasLength(1));
  });

  test('Build throws before a follow-up', () async {
    final rig = await steered(
      [callStep('c1')],
      ['first'],
      tools: freeRead(),
      release: false,
    );
    failAccounting(rig);
    rig.provider.release(0);

    final result = await rig.admitted.done;

    expect(rig.stepAt(2)!['state'], 'failed');
    expect(rig.stepAt(2), isNot(contains('steers')));
    expect(result.state, 'stopped');
    expect(rig.req('s1'), containsPair('reason', 'dropped: stopped'));
  });

  test('Native safety ceiling', () async {
    const steer = 'steer that tips the ceiling';
    final rig = await steered(
      [textOnly('one'), textOnly('never sent')],
      [steer],
      config: nativeSettings(),
      providerId: 'openai',
      model: 'gpt-5.5',
      // Step 1 stays under the threshold; the candidate after it, holding
      // the answer, estimates 110,000 without the steer and 130,000 with it.
      estimator: (r) => carries(r, steer)
          ? 130000
          : r.items.any((i) => i is AssistantMessage)
          ? 110000
          : 90000,
    );

    final result = await rig.admitted.done;

    expect(
      rig.req('s1'),
      containsPair(
        'reason',
        'dropped: request too large (submission safety ceiling exceeded)',
      ),
    );
    expect(rig.provider.requests, hasLength(1));
    expect(result.state, 'done');
  });

  test('Calibration cap', () async {
    const steer = 'steer that tips the cap';
    final rig = await steered(
      [
        [
          CompactionItem(compactionItem('A'), outputIndex: 0),
          const TextDelta('one'),
          endTurn,
        ],
        textOnly('never sent'),
      ],
      [steer],
      config: nativeSettings(),
      providerId: 'openai',
      model: 'gpt-5.5',
      estimator: (r) => carries(r, steer) ? 55000 : 45000,
    );

    await rig.admitted.done;

    expect(
      rig.req('s1'),
      containsPair(
        'reason',
        'dropped: request too large (retained-content calibration cap '
            'exceeded)',
      ),
    );
    expect(rig.provider.requests, hasLength(1));
  });

  test('Configured window', () async {
    const steer = 'steer past the window';
    // A boundary from an earlier provider-native run leaves usage unknown.
    final first = await SteerRig.create(
      [
        [
          CompactionItem(compactionItem('A'), outputIndex: 0),
          const TextDelta('zero'),
          endTurn,
        ],
      ],
      config: nativeSettings(),
      providerId: 'openai',
      model: 'gpt-5.5',
      estimate: 5000,
    );
    addTearDown(first.close);
    await (await first.start('r0', 'zero')).done;
    await first.close();
    final rig = await SteerRig.create(
      [textOnly('one'), textOnly('never sent')],
      config: nativeSettings(off: true, window: 128000),
      providerId: 'openai',
      model: 'gpt-5.5',
      root: first.root,
      reopen: true,
    );
    addTearDown(rig.close);
    rig.provider.estimator = (r) => carries(r, steer) ? 140000 : 120000;
    rig.provider.hold(0);
    await rig.start('r1', 'go');
    await rig.provider.reached(0);
    await rig.steer('s1', steer);
    rig.provider.release(0);

    await rig.admitted.done;

    expect(
      rig.req('s1'),
      containsPair(
        'reason',
        'dropped: request too large (context overflow: unknown tokens in '
            'use; rewind or start a new session)',
      ),
    );
    expect(rig.steeredTexts, isEmpty);
    expect(rig.provider.requests, hasLength(1));
  });

  test('Next submit after a drop', () async {
    final rig = await steered([bigAnswer(), textOnly('fixed')], [large]);
    await rig.admitted.done;

    await (await rig.start('r2', 'short fix')).done;

    final request = rig.provider.requests.last;
    expect(carries(request, 'short fix'), isTrue);
    expect(carries(request, large), isFalse);
    expect(describe(request), contains('assistant:$history'));
  });

  test('Oversized head and a small steer', () async {
    final rig = await steered(
      [
        [TextDelta('h' * (900 * 1024)), endTurn],
      ],
      ['a' * (150 * 1024), 'b' * (20 * 1024)],
      release: false,
    );
    var builds = 0;
    rig.onCaptured = () async => builds++;
    rig.provider.release(0);

    final result = await rig.admitted.done;

    for (final id in ['s1', 's2']) {
      expect(rig.req(id)!['reason'], startsWith('dropped: request too large'));
    }
    expect(builds, inInclusiveRange(1, 2));
    expect(rig.steps, hasLength(1));
    expect(rig.provider.requests, hasLength(1));
    expect(result.state, 'done');
  });

  test('Calls still need a follow-up', () async {
    final rig = await steered(
      [bigCall('c1'), textOnly('two')],
      [large],
      tools: freeRead(),
    );

    expect((await rig.admitted.done).state, 'done');
    expect(rig.req('s1'), containsPair('reason', bodyGuard));
    expect(rig.steps, hasLength(2));
    expect(rig.stepAt(2), isNot(contains('steers')));
    expect(describe(rig.provider.requests[1]), contains('output:c1'));
  });

  test('Job changes between build and record', () async {
    final rig = await steered(
      [textOnly('one'), callStep('c1'), textOnly('three')],
      [],
      tools: freeRead(),
      release: false,
    );
    await rig.writer.apply(
      JournalRecord(
        turn: rig.writer.currentTurn,
        path: 'jobs/j-1',
        op: Op.set,
        value: {'kind': 'bash', 'cmd': 'sleep 30', 'state': 'pending'},
      ),
    );
    await rig.steer('s1', 'first');
    rig.onCaptured = () async {
      rig.onCaptured = null;
      await rig.writer.apply(
        JournalRecord(
          turn: rig.writer.currentTurn,
          path: 'jobs/j-1',
          op: Op.merge,
          value: {'state': 'running'},
        ),
      );
    };
    rig.provider.release(0);

    await rig.admitted.done;

    final step = rig.stepAt(2)!;
    final sensorium = step['sensorium']! as Map<String, Object?>;
    final sent = rig.provider.requests[1].items.last as UserMessage;
    expect(sent.text, sensorium['text']);
    expect(sent.text, contains('j-1'));
    expect(sent.text, contains('pending'));
    final lines = File(journalOf(rig.writer.sessionDir).path).readAsLinesSync();
    final running = lines.indexWhere(
      (l) => l.contains('"jobs/j-1"') && l.contains('"running"'),
    );
    final runningOffset = lines
        .take(running)
        .fold<int>(0, (sum, l) => sum + utf8.encode(l).length + 1);
    final source = sensorium['source']! as Map<String, Object?>;
    expect(source['offset'], lessThanOrEqualTo(runningOffset));
    final next = rig.provider.requests[2].items.last as UserMessage;
    expect(next.text, contains('j-1'));
    expect(next.text, contains('running'));
  });
}
