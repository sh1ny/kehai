import 'package:kehai/src/tui/model/client_model.dart';
import 'package:test/test.dart';

import 'selection_rig.dart';

void main() {
  test('Model picker during a turn', () {
    final rig = SteerRig()..hello();
    rig.start('go');

    rig.command('model');

    expect(rig.model.overlay, isNull);
    expect(rig.sent('select'), isEmpty);
    expect(rig.notice, Notices.modelAfterTurn);
  });

  test('Refused model', () {
    final rig = SteerRig()..hello(model: astra);
    rig.command('model');
    rig.down();
    rig.enter();
    expect(rig.sent('select').single['model'], sol);

    rig.selectRefused('model gpt-6.1-sol is not available on this route');

    final drawn = rig.statusDrawn();
    expect(drawn, contains(astra));
    expect(drawn, isNot(contains(sol)));
    expect(rig.notice, contains('model gpt-6.1-sol is not available'));
  });
}
