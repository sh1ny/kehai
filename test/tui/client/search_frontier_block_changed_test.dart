// Search frontier block changed: when the block holding a saturated
// search's frontier changes, the scan starts that block again; when it is
// removed, the scan moves to the next block.
import 'package:kehai/src/tui/model/search.dart';
import 'package:test/test.dart';

import 'search_rig.dart';

const _a = 'body/steps/s-00000001';
const _b = 'body/steps/s-00000002';
const _c = 'body/steps/s-00000003';

/// A search for `retry` stopped at 10,000: 9,900 in A and 100 of B's
/// 1,000, with 500 more in C.
(BlockList, TranscriptSearch) _saturated() {
  final blocks = BlockList([
    textBlock('s-00000001', retries(9900)),
    textBlock('s-00000002', retries(1000)),
    textBlock('s-00000003', retries(500)),
  ]);
  final search = TranscriptSearch(blocks.call)..setQuery('retry');
  finish(search);
  expect(search.status, '1/10000+');
  expect(search.matchesIn(_b), hasLength(100));
  expect(search.matchesIn(_c), isEmpty);
  return (blocks, search);
}

void main() {
  test('Frontier block replaced by shorter text', () {
    final (blocks, search) = _saturated();
    final selected = search.selected;
    expect(selected?.block, _a);
    // The new text ends before the old frontier, 100 matches into B.
    final shorter = retries(20);
    expect(shorter.length, lessThan(100 * 6));
    blocks.set('s-00000002', shorter);

    final scanned = <SearchSlice>[];
    finish(search, each: () => scanned.addAll(search.slices));

    expect(scanned.where((s) => s.block == _b), hasLength(1));
    expect(scanned.firstWhere((s) => s.block == _b).from, 0);
    expect(search.matchesIn(_b), occurrences(shorter, 'retry'));
    expect(search.matchesIn(_c), hasLength(80));
    expect(search.count, searchCap);
    expect(search.status, '1/10000+');
    expect(search.selected, selected);
  });

  test('Frontier block removed', () {
    final (blocks, search) = _saturated();
    final selected = search.selected;
    blocks.remove('s-00000002');

    final scanned = <SearchSlice>[];
    finish(search, each: () => scanned.addAll(search.slices));

    expect(scanned.first.block, _c);
    expect(scanned.first.from, 0);
    expect(search.matchesIn(_b), isEmpty);
    expect(search.matchesIn(_c), hasLength(100));
    expect(search.status, '1/10000+');
    expect(search.selected, selected);
  });

  test('Replacement block saturates the search', () {
    // B is larger than a frame's slice and holds no match yet, so the
    // first frame stops inside it.
    final blocks = BlockList([
      textBlock('s-00000001', retries(9900)),
      textBlock('s-00000002', 'z' * (300 * 1024)),
      textBlock('s-00000003', retries(500)),
    ]);
    final search = TranscriptSearch(blocks.call)..setQuery('retry');
    frame(search);
    expect(search.slices.last.block, _b);
    expect(search.working, isTrue);

    final replacement = retries(500);
    blocks.set('s-00000002', replacement);
    final scanned = <SearchSlice>[];
    finish(search, each: () => scanned.addAll(search.slices));
    final expected = occurrences(replacement, 'retry');
    expect(search.matchesIn(_b), expected.sublist(0, 100));
    expect(search.status, '1/10000+');
    expect(scanned.first.block, _b);
    expect(scanned.first.from, 0);

    blocks.set('s-00000001', retries(9700));
    finish(search, each: () => scanned.addAll(search.slices));
    expect(search.matchesIn(_a), hasLength(9700));
    expect(search.matchesIn(_b), expected.sublist(0, 300));
    expect(search.count, searchCap);
    expect(search.status, '1/10000+');
    // The second scan of B starts at its frontier, not its start.
    final resumed = scanned.where((s) => s.block == _b).last;
    expect(resumed.from, greaterThan(0));
    expect(scanned.where((s) => s.block == _c), isEmpty);
  });
}
