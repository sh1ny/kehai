/// terminal-client → Pending text budget.
library;

import 'package:kehai/src/tui/model/client_model.dart';
import 'package:test/test.dart';

import 'steer_rig.dart';

void main() {
  test('Draft full with a steer pending', () {
    final rig = SteerRig()..start('go');
    rig.write(bytesOf(900 * kib, 's'));
    rig.altM();
    expect(rig.steers, hasLength(1));
    rig.queue(bytesOf(1590 * kib, 'q'));
    rig.write(bytesOf(1590 * kib, 'd'));
    final before = rig.model.budgetUsed;

    rig.paste(bytesOf(100 * kib, 'p'));

    expect(rig.notice, Notices.pasteRefused);
    expect(rig.draft, bytesOf(1590 * kib, 'd'));
    expect(rig.model.budgetUsed, before);

    rig.refuse(rig.lastSteer, 'idle: no exchange is running');
    expect(rig.model.budgetUsed, lessThanOrEqualTo(4 * mib));
    expect(rig.draft, startsWith(bytesOf(900 * kib, 's')));
  });
}
