// A copy takes only text the client holds, within the route's limit, built
// a bounded slice a frame; it is refused when the selection changed before
// the handoff, and fixed after it.
import 'package:kehai/src/tui/clipboard/clipboard_routes.dart';
import 'package:kehai/src/tui/clipboard/copier.dart';
import 'package:kehai/src/tui/clipboard/selection_copy.dart';
import 'package:kehai/src/tui/model/result_loader.dart' show pageLines;
import 'package:test/test.dart';

import 'clipboard_rig.dart';

ListSource sourceOf(SelectionCopy payload) => payload.source as ListSource;

void main() {
  test('Selection over the limit', () async {
    final starter = FakeStarter();
    final rig = CopyRig((_) => starter.route);
    rig.copyNow('x' * (6 << 20));
    await settle();
    expect(rig.notices, ['selection too large to copy (limit 4 MiB)']);
    expect(starter.helpers, isEmpty);
  });

  test('Selection with an unloaded page', () async {
    final starter = FakeStarter();
    final rig = CopyRig((_) => starter.route);
    // An unfolded card whose result has three pages; the second was
    // evicted. The source offers no way to read: it only holds lines.
    final source = ListSource([cardBlock('body/calls/c-1')])
      ..folded = false
      ..totals['h1'] = pageLines * 3
      ..lines['h1'] = {
        for (var l = 1; l <= pageLines * 3; l++)
          if (l <= pageLines || l > pageLines * 2) l: 'line $l',
      };
    rig.copier.request(
      SelectionCopy(
        source,
        const SelectionPoint(0, 0, part: SelectionPart.output, line: 1),
        SelectionPoint(0, 8, part: SelectionPart.output, line: pageLines * 3),
      ),
    );
    rig.build();
    await settle();
    expect(rig.notices, [CopyNotices.notLoaded]);
    expect(
      CopyNotices.notLoaded,
      'copy failed: part of the selection is not loaded',
    );
    expect(starter.helpers, isEmpty);
  });

  test('Waiting copy after a resync', () async {
    final starter = FakeStarter()..hold = true;
    final rig = CopyRig((_) => starter.route);
    rig.copyNow('first');
    await settle();
    final waiting = rig.copy('second');
    sourceOf(waiting).generation++;
    final helper = starter.release(0);
    await settle();
    helper.exit(0);
    await settle();
    rig.build();
    await settle();
    expect(rig.notices, ['copied 5 characters', CopyNotices.selectionChanged]);
    expect(starter.gates, hasLength(1), reason: 'nothing started for it');
  });

  test('Selection over many short blocks', () async {
    final starter = FakeStarter();
    final rig = CopyRig((_) => starter.route);
    final blocks = [
      for (var i = 0; i < 200000; i++)
        textBlock('body/steps/s-$i', 'block ${i.toString().padLeft(9, '0')}'),
    ];
    expect(blocks.first.text.length, 15);
    final source = ListSource(blocks);
    final payload = SelectionCopy(
      source,
      const SelectionPoint(0, 0),
      const SelectionPoint(199999, 15),
    );
    rig.copier.request(payload);
    var frames = 0;
    var ms = 0;
    while (rig.copier.needsFrame) {
      ms += 16;
      rig.clock.now = Duration(milliseconds: ms);
      rig.copier.frame();
      frames++;
      expect(payload.lastFrame.blocks, lessThanOrEqualTo(4096));
      expect(payload.lastFrame.bytes, lessThanOrEqualTo(256 << 10));
    }
    expect(frames, 49);
    expect(ms, 784);
    await settle();
    final helper = starter.helpers.single;
    expect(helper.closeCalls, 1);
    rig.at(884);
    helper.exit(0);
    await settle();
    expect(helper.written, hasLength(3199999));
    expect(helper.text, [for (final b in blocks) b.text].join('\n'));
    expect(rig.notices, ['copied 3199999 characters']);
  });

  test('Resync while the helper starts', () async {
    final starter = FakeStarter()..hold = true;
    final rig = CopyRig((_) => starter.route);
    final payload = rig.copyNow('some text');
    await settle();
    rig.at(100);
    sourceOf(payload).generation++;
    rig.at(200);
    final helper = starter.release(0);
    await settle();
    expect(helper.writeCalls, 0);
    expect(helper.kills, 1);
    expect(rig.notices, [CopyNotices.selectionChanged]);
  });

  test('Resync after the handoff', () async {
    final starter = FakeStarter()..configure = (h) => h.acceptClose = false;
    final rig = CopyRig((_) => starter.route);
    final payload = rig.copyNow('some text');
    await settle();
    final helper = starter.helpers.single;
    expect(helper.text, 'some text');
    sourceOf(payload).generation++;
    helper.acceptClosing();
    await settle();
    rig.at(300);
    helper.exit(0);
    await settle();
    expect(helper.kills, 0);
    expect(helper.text, 'some text');
    expect(rig.notices, ['copied 9 characters']);
  });

  test('Over the OSC 52 limit', () async {
    final out = FakeOutput();
    final rig = CopyRig((_) => Osc52Clipboard(out));
    rig.copyNow('x' * (2 << 20));
    await settle();
    expect(rig.notices, ['selection too large to copy (limit 1 MiB)']);
    expect(out.ops, isEmpty);
  });

  test('Streamed text committed during a copy', () async {
    final starter = FakeStarter();
    final rig = CopyRig((_) => starter.route);
    final blocks = [
      for (var i = 0; i < 3; i++) textBlock('body/steps/s-$i', 'y' * (1 << 20)),
    ];
    final source = ListSource(blocks);
    rig.copier.request(
      SelectionCopy(
        source,
        const SelectionPoint(0, 0),
        const SelectionPoint(2, 1 << 20),
      ),
    );
    rig.copier.frame();
    rig.copier.frame();
    expect(rig.copier.needsFrame, isTrue, reason: 'still building');
    // The streamed text of the second block is replaced by its committed
    // text.
    source.blocks = [
      blocks[0],
      textBlock('body/steps/s-1', 'committed'),
      blocks[2],
    ];
    rig.build();
    await settle();
    expect(rig.notices, [CopyNotices.selectionChanged]);
    expect(starter.helpers, isEmpty);
  });
}
