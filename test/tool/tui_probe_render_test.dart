import 'dart:isolate';

import 'package:nocterm/nocterm.dart' show NoctermTester, Size;
import 'package:test/test.dart';

import '../../tool/src/tui_probe/render.dart' show summarise;
import '../../tool/src/tui_probe/transcript_stub.dart';

List<String> wrapAll(Block block, int width, {required int unitsPerFrame}) {
  final wrap = WrapCache(width, block.revision);
  final budget = FrameBudget();
  while (!wrap.done(block)) {
    budget.units = unitsPerFrame;
    wrap.advance(block, budget, 1 << 40);
  }
  return wrap.rows;
}

void main() {
  test('slicing never changes the wrapping', () {
    final block = Block([
      'short',
      'a' * 250,
      'e${'\u0301' * 40}x',
      '中文テキスト' * 30,
      '',
      '😀 mixed text 😀' * 20,
    ]);
    final whole = wrapAll(block, 37, unitsPerFrame: 1 << 30);
    for (final units in [1, 2, 3, 7, 64]) {
      expect(wrapAll(block, 37, unitsPerFrame: units), whole, reason: '$units');
    }
    expect(whole.first, 'short');
    expect(whole.every((r) => r.runes.length <= 37 + clusterCap), isTrue);
  });

  test('a cluster holds at most 32 code points; the rest are markers', () {
    final rows = wrapAll(
      Block(['e${'\u0301' * 40}']),
      100,
      unitsPerFrame: 1 << 30,
    );
    expect(rows, hasLength(1));
    expect(rows.single.runes.where((r) => r == 0x301), hasLength(31));
    expect(capMarker.allMatches(rows.single), hasLength(9));
  });

  test('a slice of the frame budget stops inside a long line', () {
    final block = Block(['b' * (sliceUnits * 2)]);
    final wrap = WrapCache(100, 0);
    final budget = FrameBudget();
    wrap.advance(block, budget, 1 << 40);
    expect(budget.units, 0);
    expect(wrap.rows, hasLength(sliceUnits ~/ 100));
    expect(wrap.done(block), isFalse);
  });

  test('a match across a slice boundary is counted once', () {
    final text = '${'x' * (sliceUnits - 2)}needle${'y' * 10}';
    final search = SearchCursor('needle');
    final blocks = [
      Block([text]),
    ];
    while (!search.done(blocks)) {
      search.slice(blocks);
    }
    expect(search.matches, 1);
  });

  test('a slice visits at most 4,096 blocks', () {
    final blocks = [
      for (var i = 0; i < 10000; i++) Block(['x']),
    ];
    final search = SearchCursor('q')..slice(blocks);
    expect(search.block, blocksPerFrame);
  });

  test('summarise reports p50, p95 and max', () {
    final s = summarise([for (var i = 1; i <= 100; i++) i]);
    expect(s, {'p50': 50, 'p95': 95, 'max': 100});
  });

  test(
    'the one-pass view draws the anchored rows and follows the end',
    () async {
      final screens = await Isolate.run(() async {
        final tester = await NoctermTester.create(size: const Size(12, 4));
        try {
          final blocks = [
            for (var i = 0; i < 6; i++) Block(['b$i-0', 'b$i-1']),
          ];
          RenderTranscript? view;
          await tester.pumpComponent(
            OnePassView(
              blocks,
              Anchor(),
              FrameBudget(),
              created: (r) => view = r,
            ),
          );
          String screen() => [
            for (var y = 0; y < 4; y++)
              tester.terminalState.getTextAt(0, y, length: 12)!.trim(),
          ].join('|');
          final top = screen();
          view!.jumpToRow(3);
          await tester.pump();
          final jumped = screen();
          view!.scrollToEnd();
          await tester.pump();
          final end = screen();
          blocks.last.append('b5-2');
          await tester.pump();
          return [top, jumped, end, screen()];
        } finally {
          tester.dispose();
        }
      });
      expect(screens, [
        'b0-0|b0-1|b1-0|b1-1',
        'b1-1|b2-0|b2-1|b3-0',
        'b4-0|b4-1|b5-0|b5-1',
        'b4-1|b5-0|b5-1|b5-2',
      ]);
    },
  );
}
