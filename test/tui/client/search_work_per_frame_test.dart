// Search work per frame: at most 256 KiB of text and 4,096 blocks a frame,
// resuming inside a larger block; a new query cancels the scan.
import 'package:kehai/src/tui/input/events.dart';
import 'package:kehai/src/tui/model/search.dart';
import 'package:test/test.dart';

import 'search_rig.dart';
import 'tree_rig.dart';

/// 200,000 blocks of one character each.
BlockList _tiny() => BlockList([
  for (var i = 0; i < 200000; i++) textBlock(stepKey(i + 1), 'a'),
]);

void main() {
  test('Query changes during a scan', () {
    final rig = TreeRig();
    final line = '${'z' * 99}\n';
    rig.snapshot(
      treeOf(
        steps: {
          stepKey(2): step(output: [textEntry('retry${line * 10000}retry')]),
        },
      ),
      turn: 2,
    );
    final model = rig.model;
    void type(String c) => rig.input(KeyEvent(Key.char, char: c));

    rig.input(const KeyEvent(Key.char, char: '/', alt: true));
    for (final c in 're'.split('')) {
      type(c);
    }
    rig.shown;
    expect(model.search.working, isTrue);
    final key = 'body/steps/${stepKey(2)}';
    expect(model.search.slices.last.block, key);
    final reached = model.search.slices.last.to;
    expect(reached, greaterThan(0));

    type('t');
    expect(model.search.query, 'ret');
    expect(model.search.count, 0);
    rig.shown;
    // A new scan from the start, for the new query only.
    expect(model.search.slices.first.block, 'body/exchanges/x-00000001');
    expect(model.search.slices.first.from, 0);
    expect(model.search.slices.where((s) => s.block == key).first.from, 0);
    while (model.search.working) {
      rig.shown;
      expect(model.search.bytesScanned, lessThanOrEqualTo(searchSliceBytes));
    }
    expect(model.search.count, 2);
    expect(model.search.matchesIn(key), [0, 1000005]);
  });

  test('Search in one large block', () {
    final line = '${'z' * 523}\n';
    final text = line * 2000;
    expect(bytesOf(text), 1048000);
    final blocks = BlockList([textBlock(stepKey(1), text)]);
    final search = TranscriptSearch(blocks.call)..setQuery('retry');

    final frames = finish(
      search,
      each: () {
        if (search.working) expect(search.status, searchingText);
      },
    );
    expect(frames, 4);
    expect(search.status, noMatchesText);
  });

  test('Many tiny blocks with no match', () {
    final blocks = _tiny();
    final search = TranscriptSearch(blocks.call)..setQuery('retry');

    final frames = finish(search);
    expect(frames, 49);
    expect(search.status, noMatchesText);
  });

  test('Query changes during a many-block scan', () {
    final blocks = _tiny();
    final search = TranscriptSearch(blocks.call)..setQuery('retry');
    final statuses = <String>[];

    frame(search);
    expect(search.blocksVisited, searchBlockLimit);
    statuses.add(search.status);
    // The user types `x` between frames 1 and 2.
    search.setQuery('${search.query}x');
    frame(search);
    expect(search.slices.first.block, 'body/steps/${stepKey(1)}');
    statuses.add(search.status);
    final frames = finish(search, each: () => statuses.add(search.status));

    expect(frames + 1, 49);
    expect(statuses.where((s) => s == noMatchesText), hasLength(1));
    expect(statuses.last, noMatchesText);
    expect(search.query, 'retryx');
  });
}
