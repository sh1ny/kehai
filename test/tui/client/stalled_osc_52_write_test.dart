// An OSC 52 write still outstanding at the copy's deadline settles the copy
// and holds every later write until it settles.
import 'dart:convert';

import 'package:kehai/src/tui/clipboard/clipboard_routes.dart';
import 'package:kehai/src/tui/clipboard/copier.dart';
import 'package:test/test.dart';

import 'clipboard_rig.dart';

String osc52(String text) =>
    'osc52 \x1b]52;c;${base64.encode(utf8.encode(text))}\x07';

/// Copy A's write is held from 100 ms, B waits from 200 ms, the deadline
/// passes at 2,000 ms and C is asked for at 2,500 ms.
Future<(CopyRig, FakeOutput)> stalled() async {
  final out = FakeOutput()..acceptAll = false;
  final rig = CopyRig((_) => Osc52Clipboard(out));
  rig.copy('copy A');
  rig.at(100);
  rig.build();
  expect(out.ops, [osc52('copy A')]);
  rig.at(200);
  rig.copy('copy B');
  rig.at(2000);
  expect(rig.notices, [CopyNotices.mayStillApply, CopyNotices.droppedOutput]);
  expect(
    CopyNotices.mayStillApply,
    'copy timed out; the terminal may still apply it',
  );
  rig.at(2500);
  rig.copy('copy C');
  expect(rig.notices.last, CopyNotices.outputNotResponding);
  expect(
    CopyNotices.outputNotResponding,
    'copy failed: terminal output not responding',
  );
  rig.build();
  expect(rig.copier.admitFrame(), isFalse);
  expect(out.ops, [osc52('copy A')], reason: 'nothing written behind it');
  rig.at(4000);
  return (rig, out);
}

void main() {
  test('OSC 52 write outstanding at the deadline', () async {
    final (rig, out) = await stalled();
    out.accept();
    await settle();
    rig.build();
    expect(out.ops, [osc52('copy A'), 'repaint']);
    expect(rig.notices, hasLength(3), reason: 'no success notice');
    expect(rig.copier.busy, isFalse);
    expect(rig.copier.admitFrame(), isTrue);
  });

  test('Stalled OSC 52 write fails late', () async {
    final (rig, out) = await stalled();
    out.fail();
    await settle();
    expect(out.ops, [osc52('copy A'), 'recover']);
    out.accept();
    await settle();
    rig.build();
    expect(out.ops, [osc52('copy A'), 'recover']);
    expect(rig.notices, hasLength(3), reason: 'no further copy notice');
    expect(rig.copier.busy, isFalse);
    expect(rig.lost, 0);
  });
}
