/// terminal-client → Restoring an undelivered steer.
library;

import 'package:kehai/src/tui/model/client_model.dart';
import 'package:test/test.dart';

import 'steer_rig.dart';

void main() {
  test('Restore a steer', () {
    final rig = SteerRig(empty: false);
    rig.event(
      (TreeBuilder()..set(
            'meta/requests/s5',
            SteerRig.steerRecord('use the fake clock'),
          ))
          .snapshot(),
    );
    rig.write('more');

    rig.altU();
    expect(rig.model.overlay, isA<UndeliveredOverlay>());
    rig.enter();

    expect(rig.draft, 'use the fake clock\n\nmore');
    expect(rig.dismissed, ['s5']);
    expect(rig.model.statusText, isNot(contains('undelivered')));
  });

  test('Recovered text larger than the draft budget', () {
    final rig = SteerRig(empty: false);
    final tree = TreeBuilder();
    for (var i = 1; i <= 9; i++) {
      tree.set(
        'meta/requests/s$i',
        SteerRig.steerRecord(
          bytesOf(512000, '$i'),
          exchange: 'x-0000000$i',
          request: 'r$i',
        ),
      );
    }
    rig.event(tree.snapshot());
    expect(rig.draft, isEmpty);
    expect(rig.model.undelivered, hasLength(9));

    rig.altU();
    for (var i = 0; i < 9; i++) {
      rig.enter();
    }

    expect(rig.model.draft.bytes, 4096014);
    expect(rig.model.undelivered.single.id, 's9');
    expect(rig.notice, Notices.copyIt);
    expect(rig.dismissed, ['s1']);
  });
}
