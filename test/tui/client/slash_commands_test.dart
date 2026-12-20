import 'package:kehai/src/tui/model/client_model.dart';
import 'package:test/test.dart';

import 'selection_rig.dart';

void main() {
  test('Complete a command', () {
    final rig = SteerRig();
    rig.type('/se');

    rig.tab();

    expect(rig.draft, '/sense');
    rig.enter();
    expect(rig.model.overlay, isA<CommandOverlay>());
    expect((rig.model.overlay! as CommandOverlay).name, 'sense');
    expect(rig.submits, isEmpty);
  });

  test('Unknown client command', () {
    final rig = SteerRig();
    rig.write('/sens');

    rig.enter();

    expect(rig.submitted, ['/sens']);
    rig.refuse(rig.submits.single['id']! as String, 'unknown command: sens');
    expect(
      rig.frame().texts(RowKind.notice).join(),
      contains('unknown command: sens'),
    );
  });
}
