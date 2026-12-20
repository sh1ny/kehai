/// terminal-client → Pending sends.
library;

import 'package:kehai/src/tui/view/dock_layout.dart';
import 'package:test/test.dart';

import 'steer_rig.dart';

void main() {
  test('Snapshot before the reply', () {
    const text = 'use the fake clock';
    final rig = SteerRig()..start('go');
    rig.write(text);
    rig.altM();
    final id = rig.lastSteer;

    rig.resync(runningTree(rig.turn));

    expect(rig.draft, isEmpty);
    expect(rig.model.queueRows, ['steering · $text']);

    rig.reply(id);
    expect(rig.model.queueRows, ['steering · $text']);

    rig.delivered(id, text, 's-00000014');

    expect(rig.model.queueRows, isEmpty);
    final shown = rig.frame().texts(RowKind.transcript);
    expect(shown.where((row) => row.contains(text)), hasLength(1));
    expect(rig.draft, isEmpty);
  });

  test('Snapshot after admission', () {
    final rig = SteerRig()..start('go');
    rig.write('use the fake clock');
    rig.altM();
    final id = rig.lastSteer;
    rig.resync(
      runningTree(rig.turn)..set(
        'meta/requests/$id',
        SteerRig.steerRecord(
          'use the fake clock',
          request: rig.turn,
          state: 'admitted',
          reason: null,
        ),
      ),
    );

    rig.reply(id);

    final steers = rig.model.pending.where((p) => p.steer).toList();
    expect(steers, hasLength(1));
    expect(steers.single.admitted, isTrue);
    expect(rig.steers, hasLength(1));
    expect(rig.model.queueRows, hasLength(1));
  });
}
