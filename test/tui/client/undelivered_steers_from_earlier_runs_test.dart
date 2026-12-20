/// terminal-client → Undelivered steers from earlier runs.
library;

import 'package:test/test.dart';

import 'steer_rig.dart';

void main() {
  test('Steer dropped by a restart', () {
    final rig = SteerRig(empty: false);

    rig.event(
      (TreeBuilder()..set(
            'meta/requests/s5',
            SteerRig.steerRecord('use the fake clock'),
          ))
          .snapshot(),
    );

    expect(rig.model.statusText, contains('1 undelivered steers (Alt+U)'));
    expect(rig.model.undelivered.single.id, 's5');
    expect(rig.draft, isEmpty);
    expect(rig.prompt.commands, isEmpty);
  });
}
