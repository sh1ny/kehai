// Each Win32 clipboard transaction opens the clipboard with a message-only
// owner window it creates and destroys in the same synchronous run.
import 'package:kehai/src/tui/clipboard/clipboard_routes.dart';
import 'package:kehai/src/tui/clipboard/copier.dart';
import 'package:test/test.dart';

import 'clipboard_rig.dart';

void main() {
  test('Owner window passed to OpenClipboard', () {
    final win = FakeWin32();
    final rig = CopyRig((_) => WindowsClipboard(win));
    rig.copyNow('some text');
    expect(win.calls, [
      'thread',
      'create',
      'open 17',
      'empty',
      'set',
      'close',
      'destroy 17',
    ]);
    expect(rig.notices, ['copied 9 characters']);
  });

  test('Owner window unavailable', () {
    final win = FakeWin32()..createWorks = false;
    final rig = CopyRig((_) => WindowsClipboard(win));
    rig.copy('first');
    rig.copy('waiting');
    rig.copier.frame();
    expect(win.calls, ['thread', 'create']);
    expect(win.clipboardCalls, isEmpty);
    expect(rig.notices, [CopyNotices.busy]);
    expect(rig.copier.needsFrame, isTrue, reason: 'the waiting copy started');
  });

  test('Owner window destroyed after a failed open', () {
    final win = FakeWin32()..openWorks = false;
    final rig = CopyRig((_) => WindowsClipboard(win));
    rig.copy('first');
    rig.copy('waiting');
    rig.copier.frame();
    expect(win.calls, ['thread', 'create', 'open 17', 'destroy 17']);
    expect(rig.notices, [CopyNotices.busy]);
    expect(rig.copier.needsFrame, isTrue, reason: 'the waiting copy started');
    rig.copier.frame();
    expect(win.calls.where((c) => c == 'destroy 17'), hasLength(1));
    expect(win.calls.sublist(4), ['thread', 'create', 'open 18', 'destroy 18']);
  });
}
