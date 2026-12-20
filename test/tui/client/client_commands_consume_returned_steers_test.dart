/// terminal-client → Client commands consume returned steers.
library;

import 'package:kehai/src/tui/model/client_model.dart';
import 'package:test/test.dart';

import 'steer_rig.dart';

void main() {
  test('Returned steer edited into a client command', () {
    final rig = SteerRig()..start('go');
    final s3 = rig.returned('run tests');
    rig.write('/help');

    rig.enter();

    expect(rig.model.overlay, isA<HelpOverlay>());
    expect(rig.dismissed, [s3]);
    rig.esc();
    rig.end();
    rig.write('unrelated');
    rig.enter();
    final submit = rig.submits.last;
    expect(submit['text'], 'unrelated');
    rig.dismissReplied();
    rig.reply(submit['id']! as String);
    expect(rig.dismissed, [s3]);
  });

  test('Picker opened with Alt+M on a returned steer', () {
    final rig = SteerRig()..start('go');
    final s3 = rig.returned('run tests');
    rig.write('/effort');

    rig.altM();

    expect((rig.model.overlay! as CommandOverlay).name, 'effort');
    expect(rig.draft, isEmpty);
    expect(rig.dismissed, [s3]);
  });

  test('Refused concealed command keeps the ids', () {
    final rig = SteerRig()..start('go');
    final s3 = rig.returned('run tests');
    rig.home();
    rig.paste(['/quit', for (var i = 1; i < 12; i++) 'line $i'].join('\n'));
    expect(rig.model.draft.hasChip, isTrue);

    final effects = rig.enter();

    expect(effects, isNot(contains(isA<ExitClient>())));
    expect(rig.model.draft.hasChip, isTrue);
    expect(rig.draft, endsWith('run tests'));
    expect(rig.model.draftIds, {s3});
    expect(rig.dismisses, isEmpty);
  });
}
