// Search follows the transcript: a changed or removed block drops its
// matches and is scanned again if it remains, a resync scans everything
// again, and the retained matches are the first 10,000 in order.
import 'package:kehai/src/tui/input/events.dart';
import 'package:kehai/src/tui/model/search.dart';
import 'package:test/test.dart';

import 'search_rig.dart';
import 'tree_rig.dart';

const _a = 'body/steps/s-00000001';
const _b = 'body/steps/s-00000002';
const _c = 'body/steps/s-00000003';

void _open(TreeRig rig, String query) {
  rig.input(const KeyEvent(Key.char, char: '/', alt: true));
  rig.input(PasteEvent(query));
}

void _settle(TreeRig rig) {
  var frames = 0;
  do {
    rig.shown;
    expect(frames++, lessThan(100));
  } while (rig.model.needsFrame);
}

String _bar(TreeRig rig) => rig.shown.last;

void main() {
  test('Streamed match gone at commit', () {
    final rig = TreeRig();
    rig.snapshot(
      treeOf(
        prompt: 'retry the build',
        steps: {stepKey(2): step(state: 'running')},
      ),
      turn: 2,
    );
    rig.stream(2, 'I will retry now');
    _open(rig, 'retry');
    _settle(rig);
    expect(_bar(rig), contains('1/2'));
    rig.input(const KeyEvent(Key.enter));
    _settle(rig);
    expect(_bar(rig), contains('2/2'));
    expect(rig.model.search.selected?.block, 'body/steps/${stepKey(2)}');

    rig.update('body/steps/${stepKey(2)}', 'merge', {
      'state': 'completed',
      'output': [textEntry('Done, no need to try again.')],
    }, turn: 2);
    _settle(rig);

    expect(rig.model.search.count, 1);
    expect(_bar(rig), contains(matchGoneText));
  });

  test('Rewind removes the selected match', () {
    final rig = TreeRig();
    final lines = [for (var i = 0; i < 40; i++) 'line $i'];
    Map<String, Object?> steps(int last) => {
      for (var t = 1; t <= last; t++)
        stepKey(t): step(
          output: [
            textEntry(
              [
                'step $t',
                ...lines,
                if (t == 3 || t == 14) 'retry here',
              ].join('\n'),
            ),
          ],
        ),
    };
    rig.snapshot(treeOf(steps: steps(14)), turn: 14);
    rig.shown;
    // Scroll so that step 14 holds the top row, then search.
    for (var i = 0; i < 5; i++) {
      rig.input(const KeyEvent(Key.up, ctrl: true));
    }
    expect(rig.shown.first, startsWith('line'));
    _open(rig, 'retry');
    _settle(rig);
    rig.input(const KeyEvent(Key.enter));
    _settle(rig);
    expect(rig.model.search.selected?.block, 'body/steps/${stepKey(14)}');
    expect(_bar(rig), contains('2/2'));

    // The rewind removes step 14; a resync and a snapshot follow.
    rig.resync();
    expect(rig.model.search.count, 0);
    rig.snapshot(treeOf(steps: steps(13)), turn: 15);
    _settle(rig);
    expect(rig.model.search.count, 1);
    expect(rig.model.search.matchesIn('body/steps/${stepKey(14)}'), isEmpty);
    expect(
      rig.model.search.matchesIn('body/steps/${stepKey(3)}'),
      hasLength(1),
    );

    rig.input(const KeyEvent(Key.escape));
    expect(rig.model.searchOpen, isFalse);
    expect(rig.shown.first, 'step 13');
  });

  test('Text appended during a search', () {
    final blocks = BlockList([
      textBlock('s-00000001', 'retry once'),
      textBlock('s-00000002', 'and retry twice'),
    ]);
    final search = TranscriptSearch(blocks.call)..setQuery('retry');
    finish(search);
    search.next();
    expect(search.status, '2/2');

    blocks.add(textBlock('s-00000003', 'retry a third time'));
    expect(search.working, isTrue);
    final scanned = <SearchSlice>[];
    finish(search, each: () => scanned.addAll(search.slices));

    expect(scanned.map((s) => s.block), [_c]);
    expect(search.status, '2/3');
  });

  test('Saturated search loses matches', () {
    final blocks = BlockList([
      textBlock('s-00000001', retries(6000)),
      textBlock('s-00000002', retries(4000)),
      textBlock('s-00000003', retries(3000)),
    ]);
    final search = TranscriptSearch(blocks.call)..setQuery('retry');
    finish(search);
    expect(search.capped, isTrue);
    expect(search.matchesIn(_c), isEmpty);

    blocks.set('s-00000001', retries(5000));
    final scanned = <SearchSlice>[];
    finish(search, each: () => scanned.addAll(search.slices));

    expect(scanned.first.block, _a);
    // B resumes at its frontier, after its last match.
    final b = scanned.firstWhere((s) => s.block == _b);
    expect(b.from, greaterThan(0));
    expect(search.matchesIn(_a), hasLength(5000));
    expect(search.matchesIn(_b), hasLength(4000));
    expect(search.matchesIn(_c), hasLength(1000));
    expect(search.status, '1/10000+');
  });

  test('Earlier block changes before the frontier', () {
    final blocks = BlockList([
      textBlock('s-00000001', retries(9900)),
      textBlock('s-00000002', retries(500)),
      textBlock('s-00000003', retries(500)),
    ]);
    final search = TranscriptSearch(blocks.call)..setQuery('retry');
    finish(search);
    expect(search.matchesIn(_b), hasLength(100));

    blocks.set('s-00000001', retries(9700));
    final scanned = <SearchSlice>[];
    finish(search, each: () => scanned.addAll(search.slices));

    expect(scanned.map((s) => s.block).toSet(), {_a, _b});
    expect(scanned.first.block, _a);
    expect(scanned.last.block, _b);
    expect(search.matchesIn(_a), hasLength(9700));
    expect(search.matchesIn(_b), hasLength(300));
    expect(search.status, '1/10000+');
  });

  test('Earlier replacement exceeds the cap', () {
    final blocks = BlockList([
      textBlock('s-00000001', retries(9900)),
      textBlock('s-00000002', retries(500)),
      textBlock('s-00000003', retries(500)),
    ]);
    final search = TranscriptSearch(blocks.call)..setQuery('retry');
    finish(search);

    final replaced = retries(10500);
    blocks.set('s-00000001', replaced);
    final counts = <int>[];
    final scanned = <SearchSlice>[];
    finish(
      search,
      each: () {
        counts.add(search.count);
        scanned.addAll(search.slices);
      },
    );

    expect(counts.every((c) => c <= searchCap), isTrue);
    expect(
      search.matchesIn(_a),
      occurrences(replaced, 'retry').sublist(0, 10000),
    );
    expect(search.matchesIn(_b), isEmpty);
    expect(search.status, '1/10000+');
    expect(scanned.map((s) => s.block).toSet(), {_a});
  });
}
