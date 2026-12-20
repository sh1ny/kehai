// Card output reads: through `result` only, within the credits and the
// cache cap, tied to the mirror generation.
import 'package:kehai/src/tui/input/events.dart';
import 'package:kehai/src/tui/model/result_loader.dart';
import 'package:test/test.dart';

import 'tree_rig.dart';

const _ctrlO = KeyEvent(Key.char, char: 'o', ctrl: true);

List<String> _lines(String name, int count) => [
  for (var i = 1; i <= count; i++) '$name line $i',
];

/// A finished exchange whose step called one card per entry of [handles],
/// `bash <name>` with result handle `<name>`.
Map<String, Object?> _cards(List<String> handles) => treeOf(
  exchangeState: 'completed',
  steps: {
    stepKey(2): step(output: [for (final h in handles) callEntry('c-$h')]),
  },
  calls: {
    for (final h in handles)
      'c-$h': call(input: {'command': h}, summary: '$h done', handle: h),
  },
);

/// The rows of the card `bash <name>`, head to foot.
List<String> _card(TreeRig rig, String name) {
  final rows = rig.shown;
  final head = rows.indexOf('bash $name');
  expect(head, isNonNegative, reason: 'card $name is drawn');
  final foot = rows.indexWhere((r) => r.startsWith('ok · $name done'), head);
  return rows.sublist(head, foot + 1);
}

/// A read id: `c`, the run's 16 hex digits, `-` and a counter.
final _readId = RegExp(r'^c[0-9a-f]{16}-[0-9]+$');

void main() {
  test('Result read fails', () {
    final rig = TreeRig(rows: 40);
    rig.snapshot(_cards(['one', 'two']), turn: 3);
    final [first, second] = rig.open;
    expect([first['handle'], second['handle']], ['one', 'two']);

    rig.error(first, 'result read failed: gone');
    rig.reply(second, _lines('two', 120));

    expect(_card(rig, 'one'), [
      'bash one',
      'output unavailable: result read failed: gone',
      'ok · one done',
    ]);
    expect(_card(rig, 'two'), [
      'bash two',
      '+116 lines (Ctrl+O)',
      'two line 117',
      'two line 118',
      'two line 119',
      'two line 120',
      'ok · two done',
    ]);
    rig.at(const Duration(seconds: 30));
    expect(rig.reads.where((r) => r['handle'] == 'one'), hasLength(1));
  });

  group('A busy first read or a failed continuation', () {
    test('a busy first read is retried after the backoff', () {
      final rig = TreeRig();
      rig.snapshot(_cards(['one']), turn: 3);
      rig.error(rig.open.single, 'busy: too many result reads');
      expect(
        _card(rig, 'one'),
        contains('output unavailable: busy: too many result reads'),
      );
      rig.at(const Duration(milliseconds: 999));
      expect(rig.open, isEmpty);
      rig.at(const Duration(seconds: 1));
      expect(rig.open.single['handle'], 'one');
    });

    test('a failed continuation keeps its lines', () {
      final rig = TreeRig(rows: 60);
      rig.input(_ctrlO);
      rig.snapshot(_cards(['one']), turn: 3);
      rig.reply(rig.open.single, _lines('one', 30), count: 10);
      rig.error(rig.open.single, 'result read timed out');
      final card = _card(rig, 'one');
      expect(card, containsAllInOrder(['one line 1', 'one line 10']));
      expect(card, contains('output unavailable: result read timed out'));
    });
  });

  test('Result read completes after a resync', () {
    final rig = TreeRig();
    for (var i = 0; i < 7; i++) {
      rig.resync();
    }
    rig.snapshot(_cards(['one']), turn: 3);
    final old = rig.open.single;
    expect(old['id'], matches(_readId));

    rig.resync();
    rig.snapshot(_cards(['one']), turn: 3);
    final current = rig.open.last;
    expect(current['id'], allOf(matches(_readId), isNot(old['id'])));
    expect(rig.model.loader.inFlight, 2);

    rig.reply(old, _lines('old', 120));
    expect(rig.model.loader.inFlight, 1);
    expect(rig.model.loader.staged, 0);
    expect(rig.text, isNot(contains('old line')));
    expect(rig.model.loader.shown(const UnitKey.tail('one'))?.lines, isEmpty);

    rig.reply(current, _lines('one', 120));
    expect(_card(rig, 'one'), contains('one line 120'));
    expect(rig.model.loader.inFlight, 0);
    expect(rig.model.loader.staged, 0);
    expect(rig.open, isEmpty);
  });

  test('Result read completes after a resync removed its card', () {
    final rig = TreeRig();
    for (var i = 0; i < 7; i++) {
      rig.resync();
    }
    rig.snapshot(_cards(['one']), turn: 3);
    final old = rig.open.single;
    expect(old['id'], matches(_readId));

    rig.resync();
    rig.snapshot(treeOf(exchangeState: 'completed'), turn: 3);
    final sent = rig.reads.length;

    rig.reply(old, _lines('one', 120));
    expect(rig.model.loader.inFlight, 0);
    expect(rig.model.loader.staged, 0);
    expect(rig.reads, hasLength(sent));
    expect(rig.text, isNot(contains('bash one')));
    expect(rig.text, isNot(contains('one line')));
  });

  test('Wrapped lines evicted with their page', () {
    final rig = TreeRig(columns: 100);
    final wide = List.filled(4000, 'a' * 2000);
    final contents = {'one': wide};
    rig.snapshot(_cards(['one']), turn: 3);
    rig.serve(contents);
    rig.input(_ctrlO);
    rig.top();

    var peak = 0;
    void check() {
      final charge = rig.model.loader.charge;
      if (charge > peak) peak = charge;
      expect(charge, lessThanOrEqualTo(cacheCap));
    }

    rig.serve(contents, each: check);
    const first = UnitKey.page('one', 1);
    expect(rig.model.transcript.measured, contains(first));
    final firstReads = rig.reads.where(
      (r) => r['handle'] == 'one' && r['from'] == 1,
    );
    expect(firstReads, hasLength(1));

    // Down through all 100 pages, a window at a time.
    while (!rig.model.transcript.following) {
      rig.scroll(-23);
      rig.serve(contents, each: check);
    }
    expect(peak, greaterThan(cacheCap - 95616));
    expect(rig.model.loader.shown(first)?.lines ?? const {}, isEmpty);
    expect(rig.model.transcript.measured, isNot(contains(first)));
    for (final unit in rig.model.transcript.measured) {
      expect(rig.model.loader.shown(unit)?.lines, isNotEmpty);
    }

    // Back to the first page: it is read again.
    rig.top();
    rig.serve(contents, each: check);
    expect(
      rig.reads.where((r) => r['handle'] == 'one' && r['from'] == 1),
      hasLength(2),
    );
    expect(rig.model.transcript.measured, contains(first));
  });

  test('Eviction above the view', () {
    final rig = TreeRig(columns: 100);
    // A page of these lines is charged 1,487,616: two pages fit, three do
    // not.
    final big = List.filled(120, 'b' * 32000);
    final contents = {'one': big};
    rig.snapshot(_cards(['one']), turn: 3);
    rig.serve(contents);
    rig.input(_ctrlO);
    rig.top();
    rig.serve(contents, only: (r) => (r['from']! as int) <= 40);
    const first = UnitKey.page('one', 1);
    expect(rig.model.loader.shown(first)!.lines, hasLength(40));

    // Jump to page 3: the prompt's two rows, the card's head, page 1's
    // 12,800 rows and page 2's 40 line rows lie above it.
    rig.scroll(-(2 + 1 + 12800 + 40));
    rig.serve(contents, only: (r) => (r['from']! as int) > 80);
    final before = rig.model.transcript.lastWindow!;
    expect(before.rows.first.line, 81);
    expect(rig.model.loader.shown(first)!.lines, hasLength(40));
    expect(before.above, 2 + 1 + 12800 + 40);
    final shownBefore = rig.shown;

    // Page 2, nearby, needs room: page 1, out of the read window, goes.
    rig.serve(contents);
    expect(rig.model.loader.shown(first)?.lines ?? const {}, isEmpty);
    expect(rig.model.transcript.measured, isNot(contains(first)));
    final after = rig.model.transcript.lastWindow!;
    final page2 = rig.model.loader.shown(const UnitKey.page('one', 2))!;
    expect(after.above, 2 + 1 + 40 + page2.lines.length * 320);
    expect(rig.shown, shownBefore);
    expect(after.rows.first.line, 81);
  });

  test('Overlong line', () {
    final rig = TreeRig(columns: 100);
    rig.input(_ctrlO);
    rig.snapshot(_cards(['one']), turn: 3);
    final page = rig.open.single;
    expect([page['from'], page['lines']], [1, 40]);
    rig.replyWith(page, from: 1, total: 3, lines: ['short one']);
    rig.replyWith(
      rig.open.single,
      from: 2,
      total: 3,
      lines: ['c' * 65000],
      cut: true,
    );
    rig.replyWith(rig.open.single, from: 3, total: 3, lines: ['short three']);

    // The cut line wraps to 650 rows, more than the window: read the
    // card's own rows.
    final transcript = rig.model.transcript;
    final block = transcript.blocks.singleWhere((b) => b.card != null);
    final card = [for (final row in transcript.rowsOf(block, 100)) row.text];
    expect(card.first, 'bash one');
    expect(card.last, 'ok · one done');
    final cut = card.indexOf('line cut at 64 KiB');
    expect(cut, isNonNegative);
    expect(card[1], 'short one');
    expect(card[2], 'c' * 100);
    expect(card[cut - 1], 'c' * 100);
    expect(card[cut + 1], 'short three');
  });

  test('Call without a result', () {
    final rig = TreeRig();
    rig.snapshot(
      treeOf(
        exchangeState: 'failed',
        steps: {
          stepKey(2): step(output: [callEntry('c1')]),
        },
        calls: {
          'c1': call(
            status: 'failed',
            envelope: 'error',
            summary: 'storage failure',
            reason: 'storage: disk full',
          ),
        },
      ),
      turn: 3,
    );
    final rows = rig.shown;
    final head = rows.indexOf('bash dart test');
    expect(rows[head + 1], 'failed · storage failure · storage: disk full');
    rig.input(_ctrlO);
    expect(rig.reads, isEmpty);
  });

  test('Failed head read releases staged replies', () {
    final rig = TreeRig(rows: 60);
    final names = ['one', 'two', 'three', 'four', 'five'];
    rig.snapshot(_cards(names), turn: 3);
    final reads = rig.open;
    expect(reads.map((r) => r['handle']), ['one', 'two', 'three', 'four']);

    for (final read in reads.skip(1)) {
      rig.reply(read, _lines('${read['handle']}', 10));
    }
    expect(rig.model.loader.staged, 3);
    expect(rig.text, isNot(contains('two line 10')));

    rig.error(reads.first, 'result read failed: gone');
    expect(
      _card(rig, 'one'),
      contains('output unavailable: result read failed: gone'),
    );
    for (final name in names.sublist(1, 4)) {
      expect(_card(rig, name), contains('$name line 10'));
    }
    expect(rig.model.loader.staged, 0);
    expect(rig.open.single['handle'], 'five');
    expect(rig.reads.where((r) => r['handle'] == 'one'), hasLength(1));
  });
}
