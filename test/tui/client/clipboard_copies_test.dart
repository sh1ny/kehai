// Clipboard copies: one runs and one waits, each under a 2 s deadline that
// covers starting the helper, its input and its exit.
import 'package:kehai/src/tui/clipboard/clipboard_routes.dart';
import 'package:kehai/src/tui/clipboard/copier.dart';
import 'package:test/test.dart';

import 'clipboard_rig.dart';

void main() {
  test('Copy unavailable', () {
    final rig = CopyRig((_) => const NoClipboard());
    rig.copyNow('some text');
    expect(rig.notices, [CopyNotices.unavailable]);
    expect(
      CopyNotices.unavailable,
      "copy unavailable: hold Shift while selecting to use the terminal's "
      'own selection',
    );
    expect(rig.copier.busy, isFalse);
  });

  test('Clipboard helper hangs', () async {
    final starter = FakeStarter()..configure = (h) => h.exitOnKill = false;
    final rig = CopyRig((_) => starter.route);
    rig.copyNow('some text');
    await settle();
    final helper = starter.helpers.single;
    expect(helper.text, 'some text');
    expect(helper.closeCalls, 1);
    expect(rig.notices, isEmpty);

    rig.at(1999);
    expect(helper.kills, 0);
    rig.at(2000);
    expect(helper.kills, 1);
    expect(rig.notices, [CopyNotices.timedOut]);

    // Its exit settles nothing more.
    helper.exit(143);
    await settle();
    expect(rig.notices, [CopyNotices.timedOut]);
    expect(rig.copier.busy, isFalse);
  });

  test('Helper starts after the deadline', () async {
    final starter = FakeStarter()..hold = true;
    final rig = CopyRig((_) => starter.route);
    rig.copyNow('first');
    await settle();
    expect(starter.gates, hasLength(1));

    rig.at(2000);
    expect(rig.notices, [CopyNotices.timedOut]);

    rig.at(2500);
    rig.copyNow('second');
    expect(rig.notices, [
      CopyNotices.timedOut,
      CopyNotices.helperNotResponding,
    ]);
    expect(starter.gates, hasLength(1));

    rig.at(3000);
    final late = starter.release(0);
    await settle();
    expect(late.kills, 1);
    expect(late.writeCalls, 0);
    expect(late.closeCalls, 0);
    expect(rig.notices, hasLength(2));
  });

  test('Helper never reads its input', () async {
    final starter = FakeStarter()
      ..configure = (h) => h
        ..acceptWrites = false
        ..exitOnKill = false;
    final rig = CopyRig((_) => starter.route);
    rig.copyNow('x' * (3 << 20));
    await settle();
    final helper = starter.helpers.single;
    expect(helper.writeCalls, 1);
    expect(helper.closeCalls, 0);

    rig.at(500);
    rig.copy('waiting');
    expect(rig.copier.hasWaiting, isTrue);

    rig.at(2000);
    expect(helper.kills, 1);
    expect(rig.notices, [CopyNotices.timedOut]);
    expect(rig.copier.hasWaiting, isFalse);

    rig.at(2200);
    rig.copyNow('refused');
    expect(rig.notices.last, CopyNotices.helperNotResponding);

    helper.exit(143);
    await settle();
    expect(starter.helpers, hasLength(1), reason: 'the dropped copy waits');
    expect(rig.copier.busy, isFalse);

    rig.copyNow('next');
    await settle();
    expect(starter.helpers, hasLength(2));
    expect(starter.helpers.last.text, 'next');
  });
}
