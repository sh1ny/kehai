import 'package:kehai/src/tui/model/client_model.dart';
import 'package:test/test.dart';

import 'selection_rig.dart';

void main() {
  test('Switch during a turn', () {
    final rig = SteerRig()..hello(effort: 'medium');
    rig.start('go');

    rig.command('effort');
    final picker = rig.model.overlay! as PickerOverlay;
    expect(picker.options, ['low', 'medium', 'high']);
    rig.down();
    rig.enter();

    expect(rig.sent('select').single, {'type': 'select', 'effort': 'high'});
    rig.accept(effort: 'high');
    expect(rig.statusDrawn(), contains('high (next turn)'));
    rig.end();
    final drawn = rig.statusDrawn();
    expect(drawn, contains('high'));
    expect(drawn, isNot(contains('(next turn)')));
  });
}
