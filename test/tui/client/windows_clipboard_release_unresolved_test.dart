// After a failed CloseClipboard the Windows route stays unresolved until
// the clipboard is released on the opening thread, or opened on another.
import 'package:kehai/src/tui/clipboard/clipboard_routes.dart';
import 'package:kehai/src/tui/clipboard/copier.dart';
import 'package:test/test.dart';

import 'clipboard_rig.dart';

void main() {
  test('Fresh copy after a failed release', () {
    final win = FakeWin32()
      ..thread = 7
      ..closeWorks = false;
    final rig = CopyRig((_) => WindowsClipboard(win));
    rig.copyNow('first');
    expect(rig.notices.single, contains('was not released'));
    expect(rig.copier.busy, isFalse, reason: 'the operation was released');

    final before = win.clipboardCalls.length;
    rig.copyNow('second');
    expect(win.clipboardCalls.sublist(before), ['close']);
    expect(rig.notices.last, CopyNotices.stillNotReleased);
    expect(
      CopyNotices.stillNotReleased,
      'copy refused: the clipboard is still not released',
    );
  });

  test('Fresh copy after a failed transfer and release', () {
    final win = FakeWin32()
      ..thread = 7
      ..setWorks = false
      ..closeWorks = false;
    final rig = CopyRig((_) => WindowsClipboard(win));
    rig.copyNow('first');
    expect(rig.notices.single, CopyNotices.busyNotReleased);

    win
      ..setWorks = true
      ..closeWorks = true;
    final before = win.clipboardCalls.length;
    rig.copyNow('second');
    expect(win.clipboardCalls.sublist(before), [
      'close',
      'open 18',
      'empty',
      'set',
      'close',
    ]);
    expect(rig.notices.last, 'copied 6 characters');
  });

  test('Later copy on another thread', () {
    final win = FakeWin32()
      ..thread = 7
      ..closeWorks = false;
    final rig = CopyRig((_) => WindowsClipboard(win));
    rig.copyNow('first');

    win
      ..thread = 9
      ..closeWorks = true
      ..openWorks = false;
    var before = win.clipboardCalls.length;
    rig.copyNow('second');
    expect(win.clipboardCalls.sublist(before), ['open 18']);
    expect(rig.notices.last, CopyNotices.stillNotReleased);

    win.openWorks = true;
    before = win.clipboardCalls.length;
    rig.copyNow('third');
    expect(win.clipboardCalls.sublist(before), [
      'open 19',
      'empty',
      'set',
      'close',
    ]);
    expect(rig.notices.last, 'copied 5 characters');
    expect(win.threads, [7, 9, 9]);
  });
}
