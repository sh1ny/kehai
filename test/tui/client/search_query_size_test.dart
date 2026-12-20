// Search query size: a query is at most 1 KiB of UTF-8, and a slice
// restarts at most the query's length less one byte before the previous
// one ended, so a match across a slice boundary is found once.
import 'package:kehai/src/tui/input/events.dart';
import 'package:kehai/src/tui/model/search.dart';
import 'package:test/test.dart';

import 'search_rig.dart';
import 'tree_rig.dart';

void main() {
  const query = 'größe'; // 7 bytes of UTF-8

  test('Multibyte match across a slice boundary', () {
    // The occurrence starts 2 bytes before the first slice's end.
    final before = 'a' * (searchSliceBytes - 2);
    final text = before + query + 'a' * (1024 * 1024 - bytesOf(before) - 7);
    expect(bytesOf(text), 1024 * 1024);
    final blocks = BlockList([textBlock('s-00000001', text)]);
    final search = TranscriptSearch(blocks.call)..setQuery(query);

    frame(search);
    expect(search.slices.single.to, searchSliceBytes);
    final firstEnd = search.slices.single.to;
    frame(search);
    final second = search.slices.single;
    expect(second.from, firstEnd - 6);
    expect(second.to - firstEnd, greaterThanOrEqualTo(261118));
    finish(search);

    expect(search.count, 1);
    expect(search.matchesIn('body/steps/s-00000001'), [before.length]);
    expect(search.status, '1/1');
  });

  test('Multibyte match at the end of the transcript', () {
    final before = 'a' * (searchSliceBytes - 2);
    final blocks = BlockList([textBlock('s-00000001', before + query)]);
    final search = TranscriptSearch(blocks.call)..setQuery(query);

    frame(search);
    final firstEnd = search.slices.single.to;
    expect(search.count, 0);
    frame(search);
    expect(search.slices.single.to - firstEnd, 5);
    expect(search.working, isFalse);

    expect(search.count, 1);
    expect(search.status, '1/1');
  });

  test('Longest query with both boundary adjustments', () {
    // 1,020 ASCII bytes and one four-byte character: 1,024 bytes.
    final long = '${'q' * 1020}😀';
    expect(bytesOf(long), queryLimitBytes);
    // The first match crosses the first slice's end; the four-byte
    // character of the second begins 3 bytes before the second slice's
    // byte limit.
    final firstStart = searchSliceBytes - 600;
    final secondEnd = searchSliceBytes + 261118;
    final text = StringBuffer()
      ..write('a' * firstStart)
      ..write(long)
      ..write('a' * (secondEnd - 1020 - firstStart - 1024))
      ..write(long)
      ..write('a' * 1000);
    final content = text.toString();
    expect(bytesOf(content.substring(0, content.lastIndexOf('😀'))), secondEnd);
    final blocks = BlockList([textBlock('s-00000001', content)]);
    final search = TranscriptSearch(blocks.call)..setQuery(long);

    frame(search);
    final firstEnd = search.slices.single.to;
    frame(search);
    final second = search.slices.single;
    // The full 1,023 bytes back, and the slice ends before the character
    // that would pass its limit.
    expect(second.from, firstEnd - 1023);
    expect(second.to, secondEnd);
    expect(second.to - firstEnd, 261118);
    finish(search);

    expect(search.count, 2);
    expect(
      search.matchesIn('body/steps/s-00000001'),
      occurrences(content, long),
    );

    // One more byte is refused, and the query stays as it was.
    final rig = TreeRig();
    rig.snapshot(treeOf());
    rig.input(const KeyEvent(Key.char, char: '/', alt: true));
    rig.input(PasteEvent('q' * queryLimitBytes));
    expect(rig.model.search.query, 'q' * queryLimitBytes);
    expect(rig.model.notice, isNull);
    rig.input(const KeyEvent(Key.char, char: 'q'));
    expect(rig.model.search.query, 'q' * queryLimitBytes);
    expect(rig.model.notice, queryTooLongText);
  });
}
