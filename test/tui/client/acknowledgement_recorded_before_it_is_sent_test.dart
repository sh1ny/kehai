/// terminal-client → Acknowledgement recorded before it is sent.
library;

import 'package:kehai/src/tui/input/events.dart';
import 'package:test/test.dart';

import 'steer_rig.dart';

void main() {
  test('Stale snapshot while a cleared steer waits for dismissal', () {
    final rig = SteerRig(empty: false);
    rig.event(
      (TreeBuilder()..set(
            'meta/requests/s9',
            SteerRig.steerRecord('older', exchange: 'x-00000000'),
          ))
          .snapshot(),
    );
    rig.start('go');
    rig.altU();
    rig.press(const KeyEvent(Key.char, char: 'd'));
    expect(rig.dismissed, ['s9']);
    final s3 = rig.returned('run tests');

    rig.ctrlC();
    rig.resync(
      runningTree(rig.turn)
        ..set(
          'meta/requests/s9',
          SteerRig.steerRecord('older', exchange: 'x-00000000'),
        )
        ..set(
          'meta/requests/$s3',
          SteerRig.steerRecord('run tests', request: rig.turn),
        ),
    );

    expect(rig.model.undelivered, isEmpty);
    expect(rig.model.statusText, isNot(contains('undelivered')));
    expect(rig.model.dismissals, hasLength(1));
    expect(rig.dismissed, ['s9']);

    rig.dismissReplied();

    expect(rig.dismissed, ['s9', s3]);
  });
}
