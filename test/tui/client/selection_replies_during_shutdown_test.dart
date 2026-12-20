import 'package:test/test.dart';

import 'selection_rig.dart';

void main() {
  test('Selection refused after shutdown starts', () {
    final rig = SteerRig()..hello();
    rig.start('go');
    rig.queue('A');
    rig.pickEffort('high');
    rig.end();
    expect(rig.model.dispatchPending, isTrue);
    rig.write('B');

    rig.model.beginShutdown();
    rig.selectRefused('unknown effort');
    rig.frame();

    expect(rig.submitted, ['go']);
    final unsent = rig.model.unsent;
    expect(unsent.where((u) => u.$1 == 'queued, not sent').single.$2, 'A');
    expect(unsent.where((u) => u.$1 == 'draft, not sent').single.$2, 'B');
  });
}
