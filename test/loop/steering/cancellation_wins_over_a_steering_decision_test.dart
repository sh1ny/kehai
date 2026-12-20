import 'package:kehai/kehai.dart';
import 'package:test/test.dart';

import '../../support/steering_support.dart';

// turn-steering → Cancellation wins over a steering decision.
void main() {
  // History and steer text that, together, push the body past 1 MiB.
  final history = 'h' * (700 * 1024);
  final large = 's' * (400 * 1024);

  /// Starts r1 on [first], holding request 0, and admits steer s1 [text]
  /// while the step runs, then lets the step finish.
  Future<SteerRig> steeredAfter(
    List<ProviderEvent> first,
    String text, {
    GatedTool? tool,
  }) async {
    final rig = await SteerRig.create(
      [first, textOnly('never sent')],
      tools: {'read': ?tool},
    );
    addTearDown(rig.close);
    rig.provider.hold(0);
    await rig.start('r1', 'go');
    await rig.provider.reached(0);
    expect(await rig.steer('s1', text), isA<SteerAdmitted>());
    return rig;
  }

  /// Interrupts during the steered build's perception collection.
  void interruptInBuild(SteerRig rig) {
    rig.onCaptured = () async {
      rig.onCaptured = null;
      await rig.driver.interrupt();
    };
  }

  void expectCancelledDrop(SteerRig rig, ExchangeResult result) {
    expect(result.state, 'cancelled');
    expect(rig.req('s1'), containsPair('state', 'failed'));
    expect(rig.req('s1'), containsPair('reason', 'dropped: cancelled'));
    expect(rig.provider.requests, hasLength(1));
    expect(rig.steps, hasLength(1));
  }

  test('Interrupt during a failing build', () async {
    final rig = await steeredAfter([TextDelta(history), endTurn], large);
    interruptInBuild(rig);
    rig.provider.release(0);

    expectCancelledDrop(rig, await rig.admitted.done);
  });

  test('Interrupt during a build before a follow-up', () async {
    final tool = GatedTool()..gate.complete();
    final rig = await steeredAfter(callStep('c1'), 'small', tool: tool);
    interruptInBuild(rig);
    rig.provider.release(0);

    expectCancelledDrop(rig, await rig.admitted.done);
  });

  test('Interrupt during a failing build before a follow-up', () async {
    final tool = GatedTool()..gate.complete();
    final rig = await steeredAfter(
      [TextDelta(history), readCall('c1'), toolUse],
      large,
      tool: tool,
    );
    var builds = 0;
    rig.onCaptured = () async {
      if (++builds == 1) await rig.driver.interrupt();
    };
    rig.provider.release(0);

    expectCancelledDrop(rig, await rig.admitted.done);
    expect(builds, 1, reason: 'no unsteered follow-up was built');
  });

  test('Interrupt while rejection drops are written', () async {
    final rig = await steeredAfter([TextDelta(history), endTurn], large);
    final held = rig.holds.holdWhen(
      (l) => l.contains('"meta/requests/s1"') && l.contains('too large'),
    );
    rig.provider.release(0);
    await held.reached;
    final interrupted = rig.driver.interrupt();
    held.release();
    await interrupted;

    final result = await rig.admitted.done;
    expect(result.state, 'cancelled');
    expect(
      rig.req('s1'),
      containsPair(
        'reason',
        'dropped: request too large (serialized request exceeds 1 MiB)',
      ),
    );
  });
}
