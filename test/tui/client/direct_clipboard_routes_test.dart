// Direct clipboard routes: a Win32 copy succeeds when the three transfer
// calls do, an OSC 52 copy once its sequence is written; a failed transfer
// gives only a failure notice, and a failed release drops the waiting copy.
import 'dart:convert';

import 'package:kehai/src/tui/clipboard/clipboard_routes.dart';
import 'package:kehai/src/tui/clipboard/copier.dart';
import 'package:test/test.dart';

import 'clipboard_rig.dart';

String osc52(String text) =>
    'osc52 \x1b]52;c;${base64.encode(utf8.encode(text))}\x07';

void main() {
  test('Windows copy succeeds', () {
    final win = FakeWin32();
    final rig = CopyRig((_) => WindowsClipboard(win));
    rig.copyNow('some text');
    expect(win.clipboardCalls, ['open 17', 'empty', 'set', 'close']);
    expect(win.texts, ['some text']);
    expect(rig.notices, ['copied 9 characters']);
    expect(rig.copier.busy, isFalse);
  });

  group('Windows clipboard call fails', () {
    test('open fails', () {
      final win = FakeWin32()..openWorks = false;
      final rig = CopyRig((_) => WindowsClipboard(win));
      rig.copy('first');
      rig.copy('waiting');
      win.calls.clear();
      expect(rig.copier.hasWaiting, isTrue);
      rig.copier.frame();
      expect(rig.notices.first, CopyNotices.busy);
      expect(win.clipboardCalls.first, startsWith('open'));
      expect(win.clipboardCalls, isNot(contains('close')));
      // The waiting copy started at once; it builds in the next frame.
      expect(rig.copier.needsFrame, isTrue);
      rig.copier.frame();
      expect(win.threads, hasLength(2));
      expect(rig.notices, [CopyNotices.busy, CopyNotices.busy]);
    });

    test('set fails, close succeeds', () {
      final win = FakeWin32()..setWorks = false;
      final rig = CopyRig((_) => WindowsClipboard(win));
      rig.copy('first');
      rig.copy('waiting');
      rig.copier.frame();
      expect(rig.notices.first, CopyNotices.busy);
      expect(win.clipboardCalls.take(4), ['open 17', 'empty', 'set', 'close']);
      expect(rig.copier.needsFrame, isTrue, reason: 'the waiting copy started');
      rig.copier.frame();
      expect(win.threads, hasLength(2));
      expect(win.texts, ['first', 'waiting']);
      expect(rig.notices.where((n) => n.startsWith('copied')), isEmpty);
    });
  });

  test('OSC 52 write fails', () async {
    final out = FakeOutput()..acceptAll = false;
    final rig = CopyRig((_) => Osc52Clipboard(out));
    rig.copyNow('first');
    rig.copy('waiting');
    expect(out.ops, [osc52('first')]);
    out.fail();
    await settle();
    expect(out.ops, [osc52('first'), 'recover']);
    expect(rig.notices, isEmpty);
    expect(rig.copier.needsFrame, isFalse, reason: 'waits for the recovery');

    out.accept();
    await settle();
    expect(rig.notices, [CopyNotices.writeFailed]);
    rig.build();
    expect(out.ops, [osc52('first'), 'recover', osc52('waiting')]);
  });

  test('OSC 52 copy refused before the write', () async {
    final out = FakeOutput();
    final rig = CopyRig((_) => Osc52Clipboard(out));
    rig.copy('x' * ((1 << 20) + 1));
    rig.copy('waiting');
    rig.build();
    await settle();
    expect(rig.notices.first, 'selection too large to copy (limit 1 MiB)');
    expect(out.ops, [osc52('waiting')]);
  });

  test('Windows clipboard not released', () {
    final win = FakeWin32()..closeWorks = false;
    final rig = CopyRig((_) => WindowsClipboard(win));
    rig.copy('some text');
    rig.copy('waiting');
    rig.copier.frame();
    expect(rig.notices, [
      'copied 9 characters, but the clipboard was not released',
      CopyNotices.droppedNotReleased,
    ]);
    expect(win.clipboardCalls.where((c) => c == 'set'), hasLength(1));
    expect(win.threads, hasLength(1), reason: 'the waiting copy never ran');
    expect(rig.copier.busy, isFalse);
    expect(rig.copier.hasWaiting, isFalse);
  });

  test('Escaped Windows copy with failed release', () {
    final win = FakeWin32()..closeWorks = false;
    final rig = CopyRig((_) => WindowsClipboard(win));
    rig.copyResultLine('before\u0000after');
    rig.copy('waiting');
    rig.copier.frame();
    expect(win.texts, [r'before\u{0000}after']);
    expect(rig.notices, [
      'copied 19 characters; control characters escaped, but the '
          'clipboard was not released',
      'copy dropped: the clipboard was not released',
    ]);
    expect(win.clipboardCalls.where((c) => c == 'set'), hasLength(1));
    expect(win.threads, hasLength(1));
  });

  test('Windows transfer and release both fail', () {
    final win = FakeWin32()
      ..setWorks = false
      ..closeWorks = false;
    final rig = CopyRig((_) => WindowsClipboard(win));
    rig.copy('some text');
    rig.copy('waiting');
    rig.copier.frame();
    expect(rig.notices, [
      'copy failed: the clipboard is busy or unavailable and was not released',
      CopyNotices.droppedNotReleased,
    ]);
    expect(win.clipboardCalls, ['open 17', 'empty', 'set', 'close']);
    expect(win.threads, hasLength(1));
  });
}
