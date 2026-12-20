// Bounded work in a visible frame: at most 256 KiB of text for visible
// rows and 256 KiB and 4,096 blocks of background rewrap a frame; a
// cluster holds at most 32 code points.
import 'package:kehai/src/tui/input/events.dart';
import 'package:kehai/src/tui/model/result_loader.dart';
import 'package:kehai/src/tui/model/transcript.dart';
import 'package:test/test.dart';

import 'search_rig.dart' show textBlock;
import 'client_support.dart' show TestClock;
import 'tree_rig.dart';

void main() {
  test('Combining marks in one cluster', () {
    final rig = TreeRig();
    final text = 'a${'\u0301' * 524288}';
    rig.snapshot(
      treeOf(
        exchangeState: 'completed',
        steps: {
          stepKey(2): step(output: [textEntry(text)]),
        },
      ),
      turn: 2,
    );
    final key = 'body/steps/${stepKey(2)}';
    final reached = <int>[];
    var frames = 0;
    List<String> rows;
    do {
      rows = rig.shown;
      final work = rig.model.transcript.work;
      final mine = work.slices.where((s) => s.$1 == key).toList();
      // Byte counts: one byte for the base, two for each mark.
      int at(int offset) => offset == 0 ? 0 : 1 + (offset - 1) * 2;
      final bytes = mine.fold(0, (sum, s) => sum + at(s.$3) - at(s.$2));
      expect(bytes, lessThanOrEqualTo(frameBytes));
      for (final slice in mine) {
        expect(slice.$3, greaterThan(slice.$2));
        reached.add(slice.$3);
      }
      expect(++frames, lessThan(20));
    } while (rig.model.needsFrame);

    // Each slice went further than the one before.
    for (var i = 1; i < reached.length; i++) {
      expect(reached[i], greaterThan(reached[i - 1]));
    }
    expect(frames, greaterThan(4));
    expect(rows, isNot(contains(pendingRowText)));
    // The settled exchange's usage footer follows its text.
    expect(rows.last, 'usage unknown');
    expect(rows[rows.length - 2], endsWith(r'\u{0301}'));

    // The first cluster: the base and 31 marks; every later mark is a
    // marker of its own.
    rig.input(const KeyEvent(Key.home, ctrl: true));
    final top = rig.shown.firstWhere((r) => r.startsWith('a'));
    expect(top, startsWith('a${'\u0301' * 31}\\u{0301}\\u{0301}'));
  });

  test('Width change over many tiny blocks', () {
    final blocks = [
      for (var i = 0; i < 200000; i++) textBlock(stepKey(i + 1), 'b'),
    ];
    final clock = TestClock();
    final transcript = Transcript(
      loader: ResultLoader(clock: clock.call),
      blocks: () => blocks,
    );

    /// One frame at [width]: its work, checked against the limits.
    FrameWork frame(int width) {
      transcript.beginFrame();
      transcript.window(width, 30);
      transcript.background();
      transcript.endFrame();
      final work = transcript.work;
      expect(work.visibleBytes, lessThanOrEqualTo(frameBytes));
      expect(work.backgroundBytes, lessThanOrEqualTo(frameBytes));
      expect(work.backgroundBlocks, lessThanOrEqualTo(frameBlocks));
      return work;
    }

    var guard = 0;
    do {
      frame(100);
      expect(guard++, lessThan(60));
    } while (transcript.rewrapping);
    transcript.scrollBy(100000);
    frame(100);
    final top = transcript.lastWindow!.topBlock;
    expect(top, 'body/steps/${stepKey(100000 - 28)}');

    for (var i = 0; i < 3; i++) {
      frame(120);
      expect(transcript.lastWindow!.topBlock, top);
    }
    expect(transcript.rewrapping, isTrue);

    // The second change restarts the rewrap at the anchor.
    final restart = frame(90);
    expect(restart.slices.first.$1, top);
    expect(transcript.cachedWidths, {90});
    var frames = 1;
    while (transcript.rewrapping) {
      frame(90);
      expect(transcript.lastWindow!.topBlock, top);
      expect(++frames, lessThanOrEqualTo(49));
    }
    expect(transcript.lastWindow!.topBlock, top);
  });
}
