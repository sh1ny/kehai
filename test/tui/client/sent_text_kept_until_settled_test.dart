/// terminal-client → Sent text kept until settled.
library;

import 'package:test/test.dart';

import 'steer_rig.dart';

void main() {
  test('Steer outcome unknown', () {
    final rig = SteerRig()..start('go');
    rig.write('use the fake clock');
    rig.altM();
    final id = rig.lastSteer;

    rig.resync(runningTree(rig.turn));
    rig.frame();

    final held = rig.model.pending.where((p) => p.steer).single;
    expect(held.id, id);
    expect(held.text, 'use the fake clock');
    expect(rig.steers, hasLength(1));
    expect(rig.draft, isEmpty);
  });
}
