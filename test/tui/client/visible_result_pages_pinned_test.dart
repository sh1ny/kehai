/// terminal-client → Visible result pages pinned.
library;

import 'package:kehai/src/tui/model/result_loader.dart';
import 'package:test/test.dart';

import 'loader_rig.dart';

const _h = 'r/000000000001';

/// 80 lines of 60,000 ASCII `a` characters: 600 rows each at width 100.
Rig _bigPages() => Rig()..content[_h] = List.filled(80, ascii(60000));

/// Eight results of four 1 KiB lines each.
Rig _eight() {
  final rig = Rig();
  for (var i = 1; i <= 8; i++) {
    rig.content['r/00000000000$i'] = List.filled(4, ascii(1024));
  }
  return rig;
}

String _card(int i) => 'r/00000000000$i';

List<ViewUnit> _tails(Iterable<String> handles) => [
  for (final h in handles) ViewUnit(UnitKey.tail(h)),
];

void main() {
  test('Cache saturated by the viewport', () {
    final rig = _bigPages();
    const p1 = UnitKey.page(_h, 1);
    const p2 = UnitKey.page(_h, 2);
    expect(chargeOf(ascii(60000), 100), 69664);
    rig.view([
      const ViewUnit(p1, firstVisible: 40),
      const ViewUnit(p2, firstVisible: 41),
    ]);
    rig.drain(max: 1);
    expect(rig.held(p1), [for (var l = 1; l <= 40; l++) l]);
    expect(rig.held(p2), [for (var l = 41; l <= 60; l++) l]);
    expect(rig.loader.shown(p2)!.notLoaded, isTrue);
    expect(rig.loader.shown(p1)!.notLoaded, isFalse);
    expect(rig.loader.charge, 2786816 + 1393536);
    final reads = rig.sent.length;
    rig.at(const Duration(seconds: 5));
    expect(rig.sent, hasLength(reads), reason: 'no further result read');
    rig.expectNoRangeReadTwice(_h);
  });

  test('Replies out of order before a frame', () {
    final rig = _eight();
    rig.view(_tails([for (var i = 1; i <= 8; i++) _card(i)]));
    expect(rig.sent.map((r) => r.handle), [
      for (var i = 1; i <= 4; i++) _card(i),
    ]);
    for (final read in rig.outstanding.values.toList().reversed) {
      rig.reply(read);
      if (read.handle != _card(1)) {
        expect(rig.held(UnitKey.tail(read.handle)), isEmpty, reason: 'staged');
      }
    }
    expect(rig.held(UnitKey.tail(_card(4))), [1, 2, 3, 4]);
    expect(rig.sent.map((r) => r.handle).skip(4), [
      for (var i = 5; i <= 8; i++) _card(i),
    ]);
    for (final read in rig.outstanding.values.toList().reversed) {
      rig.reply(read);
    }
    for (var i = 1; i <= 8; i++) {
      expect(rig.held(UnitKey.tail(_card(i))), [1, 2, 3, 4]);
      rig.expectNoRangeReadTwice(_card(i));
    }
    expect(rig.peakCredits, lessThanOrEqualTo(4));
  });

  test('Slow head unit', () {
    final rig = _eight();
    rig.view(_tails([for (var i = 1; i <= 8; i++) _card(i)]));
    final head = rig.outstanding.values.first;
    for (final read in rig.outstanding.values.skip(1).toList()) {
      rig.reply(read);
    }
    expect(rig.loader.staged, 3);
    expect(rig.sent.where((r) => r.handle == _card(5)), isEmpty);
    rig.reply(head);
    for (var i = 1; i <= 4; i++) {
      expect(rig.held(UnitKey.tail(_card(i))), [1, 2, 3, 4]);
    }
    expect(rig.outstanding.values.map((r) => r.handle), [
      for (var i = 5; i <= 8; i++) _card(i),
    ]);
    rig.drain();
    expect(rig.held(UnitKey.tail(_card(8))), [1, 2, 3, 4]);
  });

  test('Credits held when a new card scrolls in', () {
    final rig = _eight();
    final a = _card(1), b = _card(2), c = _card(3), d = _card(4);
    final x = _card(5);
    rig.view(_tails([a, b, c, d]));
    final reads = {for (final r in rig.outstanding.values) r.handle: r};
    rig.view(_tails([x, a, b, c, d]));
    expect(rig.sent, hasLength(4), reason: 'X holds no credit yet');
    rig.reply(reads[a]!);
    expect(rig.held(UnitKey.tail(a)), isEmpty, reason: "A's reply dropped");
    expect(rig.sent.last.handle, x, reason: "A's credit went to X");
    rig.reply(reads[b]!);
    rig.reply(reads[c]!);
    rig.reply(reads[d]!);
    expect(rig.loader.staged, 3);
    rig.reply(rig.last(x));
    expect(rig.sent.last.handle, a, reason: 'A read again');
    rig.drain();
    for (final h in [x, a, b, c, d]) {
      expect(rig.held(UnitKey.tail(h)), [1, 2, 3, 4]);
    }
    expect(rig.peakCredits, lessThanOrEqualTo(4));
  });

  test('Continuation orphaned by a view change', () {
    final rig = Rig();
    const a = 'r/0000000000a1', b = 'r/0000000000b1', c = 'r/0000000000c1';
    const x = 'r/0000000000e1';
    rig.content[a] = [ascii(10)];
    rig.content[b] = List.filled(120, ascii(40 * kib));
    rig.content[c] = [ascii(10)];
    rig.content[x] = [ascii(10)];
    rig.view(_tails([a, b, c]));
    final first = rig.last(b);
    rig.reply(first, max: 1);
    expect(rig.loader.staged, 1, reason: "B's first reply staged");
    final continuation = rig.last(b);
    expect(rig.span(continuation), (118, 120));
    expect(rig.loader.inFlight + rig.loader.staged, 4);
    rig.view(_tails([x, a, b, c]));
    expect(rig.loader.staged, 0, reason: 'the view change dropped it');
    expect(rig.last(x), isNotNull);
    expect(rig.readsOf(b), hasLength(2), reason: 'B not read again yet');
    rig.reply(continuation);
    expect(rig.held(UnitKey.tail(b)), isEmpty);
    expect(rig.span(rig.last(b)), (117, 120), reason: 'read from line 117');
    rig.drain(max: 1);
    expect(rig.held(UnitKey.tail(b)), [117, 118, 119, 120]);
    expect(rig.peakCredits, lessThanOrEqualTo(4));
  });

  test('More than 64 units fit', () {
    final rig = Rig();
    final handles = [
      for (var i = 0; i < 70; i++) 'r/${i.toRadixString(16).padLeft(12, '0')}',
    ];
    for (final h in handles) {
      rig.content[h] = List.filled(4, ascii(100));
    }
    rig.view(_tails(handles));
    rig.drain();
    expect(rig.loader.charge, 68320);
    for (final h in handles) {
      final shown = rig.loader.shown(UnitKey.tail(h))!;
      expect(shown.lines.keys, [1, 2, 3, 4]);
      expect(shown.notLoaded, isFalse);
    }
  });

  test('Warm cache after scrolling up', () {
    final rig = _bigPages();
    const p1 = UnitKey.page(_h, 1);
    const p2 = UnitKey.page(_h, 2);
    rig.view([const ViewUnit(p2, firstVisible: 41)]);
    rig.drain(max: 1);
    expect(rig.held(p2), [for (var l = 41; l <= 80; l++) l]);
    rig.view([
      const ViewUnit(p1, firstVisible: 40),
      const ViewUnit(p2, firstVisible: 41),
    ]);
    rig.drain(max: 1);
    expect(rig.held(p1), [for (var l = 1; l <= 40; l++) l]);
    expect(rig.held(p2), [for (var l = 41; l <= 60; l++) l]);
    expect(rig.loader.charge, 2786816 + 1393536);
  });

  test('Identical output scrolled in', () {
    final rig = _eight();
    final a = _card(1), b = _card(2), c = _card(3), d = _card(4);
    rig.view(_tails([a, b, c, d]));
    // X shows A's output: the same handle and folded-tail range.
    rig.view(_tails([a, a, b, c, d]));
    expect(rig.sent, hasLength(4), reason: 'no second read');
    rig.drain();
    expect(rig.readsOf(a), hasLength(1));
    expect(rig.held(UnitKey.tail(a)), [1, 2, 3, 4]);
    expect(rig.loader.charge, 4 * (256 + 4 * chargeOf(ascii(1024), 100)));
  });

  /// A head unit in flight and B's two-reply tail: its first reply staged,
  /// its continuation in flight.
  (Rig, Sent) sharedFixture() {
    final rig = Rig();
    const a = 'r/0000000000a1', b = 'r/0000000000b1';
    rig.content[a] = [ascii(10)];
    rig.content[b] = List.filled(120, ascii(40 * kib));
    rig.view(_tails([a, b]));
    rig.reply(rig.last(b), max: 1);
    final continuation = rig.last(b);
    expect(rig.span(continuation), (118, 120));
    // X, with B's handle and range, appears above A.
    rig.view(_tails([b, a, b]));
    final replacement = rig.last(b);
    expect((replacement.from, replacement.lines), (117, 1));
    return (rig, continuation);
  }

  test('Shared unit with a staged reply scrolled to the head', () {
    final (rig, continuation) = sharedFixture();
    const b = 'r/0000000000b1';
    final replacement = rig.last(b);
    rig.reply(continuation);
    expect(rig.held(const UnitKey.tail(b)), isEmpty, reason: 'dropped');
    rig.reply(replacement);
    final again = rig.last(b);
    expect((again.from, again.lines), (118, 3), reason: 'read again');
    rig.drain(max: 1);
    expect(rig.held(const UnitKey.tail(b)), [117, 118, 119, 120]);
    expect(rig.loader.inFlight + rig.loader.staged, 0);
    expect(rig.peakCredits, lessThanOrEqualTo(4));
  });

  test('Old continuation arriving after the replacement first reply', () {
    final (rig, continuation) = sharedFixture();
    const b = 'r/0000000000b1';
    final replacement = rig.last(b);
    rig.reply(replacement);
    expect(rig.last(b), same(replacement), reason: 'no second continuation');
    rig.reply(continuation);
    rig.drain(max: 1);
    // One 40 KiB line a reply: the kept continuation brought line 118,
    // and lines 119 and 120 came in two more continuations.
    expect(
      [for (final r in rig.readsOf(b).skip(3)) rig.span(r)],
      [(119, 120), (120, 120)],
    );
    expect(rig.held(const UnitKey.tail(b)), [117, 118, 119, 120]);
    expect(rig.loader.inFlight + rig.loader.staged, 0);
  });

  test('Later reply first', () {
    Map<UnitKey, List<int>> run({required bool laterFirst}) {
      final rig = Rig();
      const f = 'r/0000000000f1', a = 'r/0000000000a1', b = 'r/0000000000b1';
      // F's two pages leave 100 KiB of charge: 2 × 256 for the units and
      // 4,091,392 for 80 lines of about 50 KiB, one line a reply.
      rig.content[f] = [
        lineCharged(51174),
        ...List.filled(79, lineCharged(51142)),
      ];
      rig.content[a] = [lineCharged(60 * kib - 256)];
      rig.content[b] = [lineCharged(35 * kib - 256), lineCharged(35 * kib)];
      rig.view([
        const ViewUnit(UnitKey.page(f, 1)),
        const ViewUnit(UnitKey.page(f, 2)),
        const ViewUnit(UnitKey.tail(a)),
        const ViewUnit(UnitKey.tail(b)),
      ]);
      while (rig.outstanding.values.any((r) => r.handle == f)) {
        rig.reply(rig.outstanding.values.firstWhere((r) => r.handle == f));
      }
      expect(rig.loader.charge, cacheCap - 100 * kib);
      final readA = rig.last(a);
      if (laterFirst) {
        rig.reply(rig.last(b), max: 1);
        expect(rig.loader.staged, 1);
        rig.reply(rig.last(b), max: 1);
        expect(rig.loader.staged, 2);
        rig.reply(readA);
      } else {
        rig.reply(readA);
        rig.drain(max: 1);
      }
      expect(rig.loader.charge, cacheCap - 5 * kib);
      expect(rig.loader.shown(const UnitKey.tail(b))!.notLoaded, isTrue);
      return {
        for (final h in [a, b]) UnitKey.tail(h): rig.held(UnitKey.tail(h)),
      };
    }

    final later = run(laterFirst: true);
    expect(later.values, [
      [1],
      [1],
    ]);
    expect(run(laterFirst: false), later);
  });

  test('Blank lines scrolled', () {
    final rig = Rig();
    rig.content[_h] = List.filled(2000 * pageLines, '');
    for (var page = 1; page <= 2000; page++) {
      rig.view([ViewUnit(UnitKey.page(_h, page))]);
      rig.drain();
    }
    expect(rig.peakCharge, lessThanOrEqualTo(cacheCap));
    expect(rig.held(const UnitKey.page(_h, 1)), isEmpty, reason: 'evicted');
    final before = rig.sent.length;
    rig.view([const ViewUnit(UnitKey.page(_h, 1))]);
    expect(rig.sent.length, before + 1);
    expect(rig.span(rig.sent.last), (1, 40));
    rig.drain();
    expect(rig.held(const UnitKey.page(_h, 1)), hasLength(40));
  });
}
