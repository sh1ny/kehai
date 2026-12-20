// A copy settles once: its first outcome gives the one notice, the one
// release and at most one start of the waiting copy; later callbacks only
// end what the copy still owns.
import 'package:kehai/src/tui/clipboard/copier.dart';
import 'package:test/test.dart';

import 'clipboard_rig.dart';

void main() {
  test('Input close fails after a nonzero exit settled the copy', () async {
    final starter = FakeStarter();
    starter.configure = (h) => h.acceptClose = starter.helpers.isNotEmpty;
    final rig = CopyRig((_) => starter.route);
    rig.copyNow('A');
    await settle();
    final a = starter.helpers.single;
    rig.copy('B');
    a.exit(1);
    await settle();
    expect(rig.notices, [CopyNotices.exitedWith(1)]);
    rig.build();
    await settle();
    expect(starter.helpers, hasLength(2));
    final b = starter.helpers.last;
    expect(b.text, 'B');

    a.failClose();
    await settle();
    expect(rig.notices, [CopyNotices.exitedWith(1)]);
    expect(rig.copier.busy, isTrue, reason: 'B still runs');
    expect(rig.copier.needsFrame, isFalse, reason: 'B is not restarted');
    expect(starter.helpers, hasLength(2));
    b.exit(0);
    await settle();
    expect(rig.notices.last, CopyNotices.copied(1));
  });

  test('Killed helper outlives the deadline after an input failure', () async {
    final starter = FakeStarter()
      ..configure = (h) => h
        ..acceptWrites = false
        ..exitOnKill = false;
    final rig = CopyRig((_) => starter.route);
    rig.copyNow('A');
    await settle();
    final a = starter.helpers.single;
    rig.at(50);
    rig.copy('B');
    rig.at(100);
    a.failWrite();
    await settle();
    expect(rig.notices, [CopyNotices.helperRejected]);
    expect(a.kills, 1);

    rig.at(2000);
    expect(rig.copier.hasWaiting, isFalse, reason: 'B is dropped');
    expect(rig.notices, [CopyNotices.helperRejected]);

    rig.at(2500);
    rig.copyNow('C');
    expect(rig.notices, [
      CopyNotices.helperRejected,
      CopyNotices.helperNotResponding,
    ]);

    rig.at(3000);
    a.exit(143);
    await settle();
    expect(rig.copier.busy, isFalse);
    expect(starter.helpers, hasLength(1), reason: 'B never starts');

    rig.at(3100);
    rig.copyNow('D');
    await settle();
    expect(starter.helpers, hasLength(2));
    expect(starter.helpers.last.writeCalls, 1);
  });

  test('Kill after an input failure exits nonzero', () async {
    final starter = FakeStarter();
    starter.configure = (h) => h.acceptWrites = starter.helpers.isNotEmpty;
    final rig = CopyRig((_) => starter.route);
    rig.copyNow('A');
    await settle();
    final a = starter.helpers.single;
    rig.copy('B');
    a.failWrite();
    await settle();
    expect(a.kills, 1);
    expect(a.exited, isTrue);
    expect(rig.notices, [CopyNotices.helperRejected]);

    rig.build();
    await settle();
    expect(starter.helpers, hasLength(2), reason: 'B started once');
    final b = starter.helpers.last;
    expect(b.text, 'B');
    b.exit(0);
    await settle();
    expect(rig.notices, [CopyNotices.helperRejected, CopyNotices.copied(1)]);
    expect(starter.helpers, hasLength(2));
  });

  test('Helper start times out and then fails', () async {
    final starter = FakeStarter()..hold = true;
    final rig = CopyRig((_) => starter.route);
    rig.copyNow('A');
    await settle();
    rig.at(500);
    rig.copy('B');

    rig.at(2000);
    expect(rig.notices, [CopyNotices.timedOut]);
    expect(rig.copier.hasWaiting, isFalse, reason: 'B is dropped');

    rig.at(2500);
    rig.copyNow('C');
    expect(rig.notices, [
      CopyNotices.timedOut,
      CopyNotices.helperNotResponding,
    ]);

    rig.at(3000);
    starter.fail(0);
    await settle();
    expect(rig.notices, hasLength(2));
    expect(rig.copier.busy, isFalse);
    expect(starter.gates, hasLength(1), reason: 'B never starts');

    rig.at(3100);
    rig.copyNow('D');
    await settle();
    expect(starter.gates, hasLength(2));
  });
}
