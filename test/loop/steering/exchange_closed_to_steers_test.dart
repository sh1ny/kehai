import 'package:kehai/kehai.dart';
import 'package:test/test.dart';

import '../../support/gated_sink.dart';
import '../../support/steering_support.dart';

// turn-steering → Exchange closed to steers.
void main() {
  test('Reservation open when a candidate is rejected', () async {
    final history = 'h' * (700 * 1024);
    final rig = await SteerRig.create([
      [TextDelta(history), endTurn],
      textOnly('never sent'),
    ]);
    addTearDown(rig.close);
    rig.provider.hold(0);
    await rig.start('r1', 'go');
    await rig.provider.reached(0);
    await rig.steer('s1', 's' * (400 * 1024));
    late GateHolders holders;
    late Future<SteerOutcome> s2;
    var builds = 0;
    rig.onCaptured = () async {
      builds++;
      holders = GateHolders(rig.runtime.writeGate);
      s2 = rig.steer('s2', 'waiting');
    };
    rig.provider.release(0);
    await until(() => builds == 1 && !rig.driver.acceptingSteers);

    final s3 = await rig.steer('s3', 'late');
    holders.releaseAll();
    final result = await rig.admitted.done;

    expect(
      s3,
      isA<SteerRefused>().having(
        (r) => r.message,
        'message',
        'idle: no exchange is running',
      ),
    );
    expect(await s2, isA<SteerAdmitted>());
    expect(rig.req('s2'), containsPair('reason', 'dropped: exchange ended'));
    expect(rig.req('s1')!['reason'], startsWith('dropped: request too large'));
    expect(rig.req('s3'), isNull);
    expect(builds, 1);
    expect(rig.provider.requests, hasLength(1));
    expect(result.state, 'done');
  });

  test('Steer just after the end decision', () async {
    final rig = await SteerRig.create([textOnly('done')]);
    addTearDown(rig.close);
    final held = rig.holds.holdWhen(
      (l) => l.contains('"body/exchanges/x-00000001"') && l.contains('"done"'),
    );
    await rig.start('r1', 'go');
    await held.reached;

    final s9 = await rig.steer('s9', 'too late');
    held.release();

    expect(
      s9,
      isA<SteerRefused>().having(
        (r) => r.message,
        'message',
        'idle: no exchange is running',
      ),
    );
    expect(rig.req('s9'), isNull);
    expect((await rig.admitted.done).state, 'done');
  });
}
