// App-owned scrolling: the window follows the end until the user scrolls;
// while scrolled up, output does not move the rows, a marker counts the
// rows below, and a width change rewraps from the anchor a slice a frame.
import 'dart:convert';

import 'package:kehai/src/tui/input/events.dart';
import 'package:kehai/src/tui/model/transcript.dart';
import 'package:test/test.dart';

import 'tree_rig.dart';

const _ctrlUp = KeyEvent(Key.up, ctrl: true);

/// A cluster of 94 bytes in one column: a base and 31 combining marks.
final _heavy = 'a${'\u20d0' * 31}';

/// [count] lines of [columns] heavy clusters each.
String _heavyLines(int count, int columns) =>
    List.filled(count, _heavy * columns).join('\n');

/// What one frame shows, and the work it did.
final class _Frame {
  _Frame(TreeRig rig)
    : rows = rig.shown,
      window = rig.model.transcript.lastWindow!,
      work = rig.model.transcript.work;

  final List<String> rows;
  final TranscriptWindow window;
  final FrameWork work;

  bool get pending => window.rows.any((r) => r.pending);
}

/// Frames until no wrapping is left, each checked by [each].
List<_Frame> _frames(TreeRig rig, {void Function(_Frame frame)? each}) {
  final frames = <_Frame>[];
  do {
    final frame = _Frame(rig);
    expect(frame.work.visibleBytes, lessThanOrEqualTo(frameBytes));
    expect(frame.work.backgroundBytes, lessThanOrEqualTo(frameBytes));
    expect(frame.work.backgroundBlocks, lessThanOrEqualTo(frameBlocks));
    each?.call(frame);
    frames.add(frame);
    expect(frames.length, lessThan(200));
  } while (rig.model.needsFrame);
  return frames;
}

/// 20 finished steps of ten heavy lines, 120 columns each.
TreeRig _heavyRig() {
  final rig = TreeRig();
  rig.snapshot(
    treeOf(
      exchangeState: 'completed',
      steps: {
        for (var t = 1; t <= 20; t++)
          stepKey(t): step(output: [textEntry(_heavyLines(10, 120))]),
      },
    ),
    turn: 20,
  );
  _frames(rig);
  return rig;
}

/// Where the top row is: its block and offset.
(String?, int?) _top(TranscriptWindow window) =>
    (window.topBlock, window.rows.first.offset);

void main() {
  test('Output while scrolled up', () {
    final rig = TreeRig();
    final lines = [for (var i = 1; i <= 200; i++) 'line $i'];
    rig.snapshot(treeOf(steps: {stepKey(2): step(state: 'running')}), turn: 2);
    rig.stream(2, lines.join('\n'));
    expect(rig.shown.last, 'line 200');

    for (var i = 0; i < 40; i++) {
      rig.input(_ctrlUp);
    }
    final scrolled = rig.shown;
    expect(scrolled.last, '40 lines below');
    expect(scrolled[scrolled.length - 2], 'line 160');

    rig.stream(2, [for (var i = 201; i <= 210; i++) '\nline $i'].join());
    final after = rig.shown;
    expect(
      after.sublist(0, after.length - 1),
      scrolled.sublist(0, scrolled.length - 1),
    );
    expect(after.last, '50 lines below');

    // The other keys: the wheel, PgDn, Ctrl+Home and Ctrl+End.
    rig.input(
      const MouseEvent(MouseAction.wheelDown, button: 0, column: 1, row: 1),
    );
    expect(rig.shown.last, '47 lines below');
    rig.input(const KeyEvent(Key.pageDown));
    final page = rig.model.transcript.lastWindow!.rows.length + 1 - 2;
    expect(rig.shown.last, '${47 - page} lines below');
    rig.input(const KeyEvent(Key.home, ctrl: true));
    expect(rig.shown.take(3), ['you', 'go', 'line 1']);
    rig.input(const KeyEvent(Key.end, ctrl: true));
    expect(rig.model.transcript.following, isTrue);
    expect(rig.shown.last, 'line 210');

    // Scrolling down to the end follows again.
    rig.input(_ctrlUp);
    expect(rig.shown.last, '1 line below');
    rig.input(const KeyEvent(Key.down, ctrl: true));
    expect(rig.model.transcript.following, isTrue);
    rig.stream(2, '\nline 211');
    expect(rig.shown.last, 'line 211');
  });

  test('Resize while scrolled', () {
    final rig = _heavyRig();
    for (var i = 0; i < 10; i++) {
      rig.input(const KeyEvent(Key.pageUp));
    }
    final before = _Frame(rig);
    final (block, offset) = _top(before.window);
    expect(block, startsWith('body/steps/'));

    rig.input(const ResizeEvent(120, 30));
    final frames = _frames(
      rig,
      each: (frame) {
        expect(frame.window.topBlock, block);
        expect(frame.window.rows.first.offset, lessThanOrEqualTo(offset!));
      },
    );

    // The first frame starts at the anchor and does not reach every
    // visible row; the next finishes them.
    final first = frames.first;
    expect(first.work.slices.first, (
      block,
      offset,
      first.work.slices.first.$3,
    ));
    expect(first.work.visibleBytes, greaterThan(frameBytes - 12000));
    expect(first.pending, isTrue);
    expect(first.rows, contains(pendingRowText));
    expect(frames[1].pending, isFalse);
    expect(frames.length, greaterThan(2));
    expect(frames.last.rows, isNot(contains(pendingRowText)));
    expect(frames.last.window.rows.first.offset, offset);
    expect(rig.model.transcript.cachedWidths, {120});
  });

  test('Resize inside a block larger than one slice', () {
    final rig = TreeRig();
    // 1 MiB of heavy text, then a plain step.
    final big = _heavyLines(93, 120);
    expect(utf8.encode(big).length, greaterThan(1024 * 1024));
    rig.snapshot(
      treeOf(
        exchangeState: 'completed',
        steps: {
          stepKey(2): step(output: [textEntry(big)]),
          stepKey(3): step(
            output: [
              textEntry([for (var i = 1; i <= 50; i++) 'line $i'].join('\n')),
            ],
          ),
        },
      ),
      turn: 3,
    );
    _frames(rig);
    rig.input(const KeyEvent(Key.home, ctrl: true));
    for (var i = 0; i < 4; i++) {
      rig.input(const KeyEvent(Key.pageDown));
    }
    final before = _Frame(rig);
    final (block, offset) = _top(before.window);
    expect(block, 'body/steps/${stepKey(2)}');
    expect(offset, greaterThan(0));

    rig.input(const ResizeEvent(120, 30));
    final frames = _frames(
      rig,
      each: (frame) {
        // The row holding the anchor stays at the top.
        final rows = frame.window.rows;
        expect(frame.window.topBlock, block);
        expect(rows.first.offset, lessThanOrEqualTo(offset!));
        if (rows.length > 1 && !rows[1].pending) {
          expect(rows[1].offset, greaterThan(offset));
        }
        final mine = frame.work.slices.where((s) => s.$1 == block);
        final bytes = mine.fold(0, (sum, s) => sum + (s.$3 - s.$2));
        expect(bytes, lessThanOrEqualTo(frameBytes));
      },
    );
    final first = frames.first;
    expect(first.work.slices.first.$2, offset);
    expect(first.rows, contains(pendingRowText));
    expect(frames.length, greaterThan(4));
    expect(frames.last.rows, isNot(contains(pendingRowText)));
    expect(rig.model.transcript.cachedWidths, {120});
  });

  test('Resizes in a row', () {
    final rig = _heavyRig();
    for (var i = 0; i < 10; i++) {
      rig.input(const KeyEvent(Key.pageUp));
    }
    final block = rig.model.transcript.lastWindow!.topBlock;

    for (final width in [120, 110, 90]) {
      rig.input(ResizeEvent(width, 30));
      final frame = _Frame(rig);
      expect(frame.window.topBlock, block);
      expect(rig.model.needsFrame, isTrue);
      // Nothing wrapped for an earlier width is kept.
      expect(rig.model.transcript.cachedWidths, {width});
    }
    _frames(rig, each: (frame) => expect(frame.window.topBlock, block));
    expect(rig.model.transcript.cachedWidths, {90});
  });
}
