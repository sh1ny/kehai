// A timed-out helper stays owned until its exit is observed: new copies
// are refused until then, even after a failed kill.
import 'package:kehai/src/tui/clipboard/copier.dart';
import 'package:test/test.dart';

import 'clipboard_rig.dart';

void main() {
  test('Kill fails, helper exits later', () async {
    final starter = FakeStarter();
    starter.configure = (h) {
      if (starter.helpers.isEmpty) {
        h
          ..killWorks = false
          ..acceptWrites = false;
      }
    };
    final rig = CopyRig((_) => starter.route);
    rig.copyNow('first');
    await settle();
    final first = starter.helpers.single;
    rig.at(2000);
    expect(first.kills, 1);
    expect(first.exited, isFalse, reason: 'the kill failed');
    expect(rig.notices, [CopyNotices.timedOut]);

    rig.at(2500);
    rig.copyNow('second');
    await settle();
    expect(rig.notices.last, CopyNotices.helperNotResponding);
    expect(
      CopyNotices.helperNotResponding,
      'copy failed: clipboard helper not responding',
    );
    expect(starter.helpers, hasLength(1));

    rig.at(3000);
    first.exit(1);
    await settle();
    rig.copyNow('third');
    await settle();
    expect(starter.helpers, hasLength(2));
    expect(starter.helpers.last.text, 'third');
    expect(starter.running, 1, reason: 'never two helpers at once');
  });

  test('Timed-out helper slow to exit', () async {
    final starter = FakeStarter();
    starter.configure = (h) {
      if (starter.helpers.isEmpty) {
        h
          ..exitOnKill = false
          ..acceptWrites = false;
      }
    };
    final rig = CopyRig((_) => starter.route);
    rig.copyNow('first');
    await settle();
    final first = starter.helpers.single;
    rig.at(2000);
    expect(first.kills, 1);
    expect(rig.notices, [CopyNotices.timedOut]);

    rig.at(3000);
    rig.copyNow('second');
    await settle();
    expect(rig.notices.last, CopyNotices.helperNotResponding);
    expect(starter.helpers, hasLength(1));

    first.exit(143);
    await settle();
    rig.copyNow('third');
    await settle();
    expect(starter.helpers, hasLength(2));
    expect(starter.helpers.last.text, 'third');
  });
}
