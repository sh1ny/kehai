// A recovery write still outstanding at the copy's deadline settles the
// copy once and holds every later write until it settles.
import 'dart:convert';

import 'package:kehai/src/tui/clipboard/clipboard_routes.dart';
import 'package:kehai/src/tui/clipboard/copier.dart';
import 'package:test/test.dart';

import 'clipboard_rig.dart';

String osc52(String text) =>
    'osc52 \x1b]52;c;${base64.encode(utf8.encode(text))}\x07';

/// Copy A's write fails at 100 ms and its recovery write is held, B waits
/// from 200 ms, the deadline passes at 2,000 ms and C is asked for at
/// 2,500 ms.
Future<(CopyRig, FakeOutput)> stalled() async {
  final out = FakeOutput()..acceptAll = false;
  final rig = CopyRig((_) => Osc52Clipboard(out));
  rig.copyNow('copy A');
  rig.at(100);
  out.fail();
  await settle();
  expect(out.ops, [osc52('copy A'), 'recover']);
  rig.at(200);
  rig.copy('copy B');
  rig.at(2000);
  expect(rig.notices, [CopyNotices.writeFailed, CopyNotices.droppedOutput]);
  rig.at(2500);
  rig.copy('copy C');
  expect(rig.notices.last, CopyNotices.outputNotResponding);
  rig.build();
  expect(rig.copier.admitFrame(), isFalse);
  expect(out.ops, [osc52('copy A'), 'recover']);
  rig.at(4000);
  return (rig, out);
}

void main() {
  test('Recovery write outstanding at the deadline', () async {
    final (rig, out) = await stalled();
    out.accept();
    await settle();
    rig.build();
    expect(rig.copier.admitFrame(), isTrue, reason: 'rendering resumes');
    expect(out.ops, [osc52('copy A'), 'recover']);
    expect(rig.notices, hasLength(3), reason: 'no second notice for A');
    expect(rig.copier.busy, isFalse);
  });

  test('Recovery write fails after the deadline', () async {
    final (rig, out) = await stalled();
    out.fail();
    await settle();
    rig.build();
    expect(rig.lost, 1, reason: 'the client shuts down');
    expect(rig.copier.admitFrame(), isFalse);
    expect(out.ops, [osc52('copy A'), 'recover']);
    expect(rig.notices, hasLength(3));
    rig.copy('later');
    rig.build();
    expect(out.ops, hasLength(2));
  });
}
