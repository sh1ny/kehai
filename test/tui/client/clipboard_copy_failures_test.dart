// Clipboard copy failures: success only after the input was written and
// closed and the helper exited 0; every failure has its own notice.
import 'package:kehai/src/tui/clipboard/copier.dart';
import 'package:kehai/src/tui/clipboard/selection_copy.dart';
import 'package:test/test.dart';

import 'clipboard_rig.dart';

void main() {
  test('Helper fails to start', () async {
    final starter = FakeStarter()..hold = true;
    final rig = CopyRig((_) => starter.route);
    rig.copyNow('first');
    rig.copy('waiting');
    await settle();
    starter.fail(0);
    await settle();
    expect(rig.notices, ['copy failed: xclip could not start']);
    expect(rig.copier.needsFrame, isTrue, reason: 'the waiting copy started');
    rig.build();
    await settle();
    expect(starter.gates, hasLength(2));
  });

  test('Broken input pipe while the helper runs', () async {
    final starter = FakeStarter()
      ..configure = (h) => h
        ..acceptWrites = false
        ..exitOnKill = false;
    final rig = CopyRig((_) => starter.route);
    rig.copyNow('first');
    await settle();
    final first = starter.helpers.single;
    rig.copy('waiting');

    rig.at(100);
    first.failWrite();
    await settle();
    expect(rig.notices, [CopyNotices.helperRejected]);
    expect(first.kills, 1);
    expect(rig.copier.needsFrame, isFalse, reason: 'held for the exit');

    rig.at(400);
    first.exit(143);
    await settle();
    expect(rig.copier.needsFrame, isTrue);
    rig.build();
    await settle();
    expect(starter.helpers, hasLength(2));
    expect(starter.running, 1);
    expect(starter.helpers.last.text, 'waiting');
    expect(rig.notices, [CopyNotices.helperRejected]);
  });

  test('Input close fails after the helper exited', () async {
    final starter = FakeStarter()..configure = (h) => h.acceptClose = false;
    final rig = CopyRig((_) => starter.route);
    rig.copyNow('first');
    await settle();
    final first = starter.helpers.single;
    rig.copy('waiting');
    first.exit(0);
    await settle();
    expect(rig.notices, isEmpty);

    first.failClose();
    await settle();
    expect(rig.notices, [CopyNotices.helperRejected]);
    expect(first.kills, 0);
    expect(rig.copier.needsFrame, isTrue, reason: 'the waiting copy started');
  });

  test('Helper exits with a nonzero status', () async {
    final starter = FakeStarter();
    final rig = CopyRig((_) => starter.route);
    rig.copyNow('some text');
    await settle();
    final helper = starter.helpers.single;
    expect(helper.text, 'some text');
    helper.exit(1);
    await settle();
    expect(rig.notices, ['copy failed: clipboard helper exited with status 1']);
  });

  test('Deadline passes while the payload is built', () async {
    final starter = FakeStarter();
    final rig = CopyRig((_) => starter.route);
    final blocks = [
      for (var i = 0; i < 200000; i++)
        textBlock('body/steps/s-$i', i.toString().padLeft(15, '0')),
    ];
    final source = ListSource(blocks);
    final payload = SelectionCopy(
      source,
      const SelectionPoint(0, 0),
      const SelectionPoint(199999, 15),
    );
    rig.copier.request(payload);
    for (var ms = 0; ms < 2000; ms += 100) {
      rig.clock.now = Duration(milliseconds: ms);
      if (ms == 500) rig.copy('waiting');
      rig.copier.frame();
    }
    expect(payload.frames, 20);
    expect(rig.notices, isEmpty);

    rig.clock.now = const Duration(milliseconds: 2000);
    rig.copier.frame();
    expect(rig.notices, [CopyNotices.timedOut]);
    expect(payload.frames, 20, reason: 'construction stopped');
    // The waiting copy started at once, in the same frame; no helper ever
    // got any of the first copy's text.
    rig.build();
    await settle();
    expect(starter.helpers.single.text, 'waiting');
  });

  test('Input close still pending after a zero exit', () async {
    final starter = FakeStarter();
    starter.configure = (h) => h.acceptClose = starter.helpers.isNotEmpty;
    final rig = CopyRig((_) => starter.route);
    rig.copyNow('first');
    await settle();
    final first = starter.helpers.single;
    rig.copy('waiting');
    rig.at(100);
    first.exit(0);
    await settle();
    expect(rig.notices, isEmpty);

    rig.at(2000);
    expect(rig.notices, [CopyNotices.timedOut]);
    expect(first.kills, 0);
    expect(rig.copier.needsFrame, isTrue, reason: 'the waiting copy started');
    rig.build();
    await settle();
    final second = starter.helpers.last;
    expect(second.text, 'waiting');

    rig.at(3000);
    first.failClose();
    await settle();
    expect(rig.notices, [CopyNotices.timedOut]);
    second.exit(0);
    await settle();
    expect(rig.notices, [
      CopyNotices.timedOut,
      CopyNotices.copied('waiting'.length),
    ]);
  });
}
