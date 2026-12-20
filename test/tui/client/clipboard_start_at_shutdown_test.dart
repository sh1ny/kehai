// A helper still being started at shutdown is killed when it appears and
// never written to; the shared 1 s guard notes what is left.
import 'dart:async';

import 'package:kehai/src/tui/clipboard/copier.dart';
import 'package:test/test.dart';

import 'clipboard_rig.dart';

void main() {
  test('Shutdown during a slow start', () async {
    final starter = FakeStarter()..hold = true;
    final rig = CopyRig((_) => starter.route);
    rig.copyNow('some text');
    await settle();
    final guard = Completer<void>();
    final notes = rig.copier.shutdown(guard.future);
    // The start takes 500 ms, inside the guard.
    final helper = starter.release(0);
    await settle();
    expect(helper.kills, 1);
    expect(helper.writeCalls, 0);
    expect(await notes, isEmpty);
    expect(guard.isCompleted, isFalse, reason: 'no wait for the guard');
  });

  test('Helper start completes after the guard', () async {
    final starter = FakeStarter()..hold = true;
    final rig = CopyRig((_) => starter.route);
    rig.copyNow('some text');
    await settle();
    final guard = Completer<void>();
    final notes = rig.copier.shutdown(guard.future);
    guard.complete();
    expect(await notes, [CopyNotices.startNotFinished]);
    expect(
      CopyNotices.startNotFinished,
      'clipboard helper start did not finish; it may still run',
    );
    final helper = starter.release(0);
    await settle();
    expect(helper.writeCalls, 0);
    expect(helper.kills, 1);
  });

  test('Helper appears during the shutdown guard and does not exit', () async {
    final starter = FakeStarter()
      ..hold = true
      ..configure = (h) => h.exitOnKill = false;
    final rig = CopyRig((_) => starter.route);
    rig.copyNow('some text');
    await settle();
    final guard = Completer<void>();
    var guards = 0;
    final notes = rig.copier.shutdown(
      guard.future.whenComplete(() {
        guards++;
      }),
    );
    var done = false;
    unawaited(notes.then((_) => done = true));
    // The process appears 400 ms into the guard and is killed.
    final helper = starter.release(0);
    await settle();
    expect(helper.kills, 1);
    expect(helper.writeCalls, 0);
    expect(done, isFalse);
    guard.complete();
    expect(await notes, [CopyNotices.didNotExit]);
    expect(guards, 1, reason: 'the one guard, not restarted');
  });
}
