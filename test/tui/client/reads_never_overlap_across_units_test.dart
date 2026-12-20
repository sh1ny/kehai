/// terminal-client → Reads never overlap across units.
library;

import 'package:kehai/src/tui/model/result_loader.dart';
import 'package:test/test.dart';

import 'loader_rig.dart';

const _h = 'r/000000000001';
const _tail = UnitKey.tail(_h);

List<int> _lines(int from, int to) => [for (var l = from; l <= to; l++) l];

/// A rig whose result [_h] has [total] one-character lines, and whose
/// client learnt that total from the result's first page.
Rig _rig(int total) {
  final rig = Rig()..content[_h] = List.filled(total, 'a');
  rig.view(const [ViewUnit(UnitKey.page(_h, 1))]);
  rig.drain();
  return rig;
}

/// A 122-line result whose total the client learnt from its first page,
/// with its read of lines 121 and 122 held.
(Rig, Sent) _endPageHeld({List<String> others = const []}) {
  final rig = _rig(122);
  for (final o in others) {
    rig.content[o] = List.filled(10, 'b');
  }
  rig.view([
    const ViewUnit(UnitKey.page(_h, 4)),
    for (final o in others) ViewUnit(UnitKey.page(o, 1)),
  ]);
  final held = rig.last(_h);
  expect(rig.span(held), (121, 122));
  return (rig, held);
}

void main() {
  test('Unfold while the tail read is held', () {
    final rig = _rig(120);
    rig.view(const [ViewUnit(_tail)]);
    final tailRead = rig.last(_h);
    expect(rig.span(tailRead), (117, 120));
    rig.view(const [ViewUnit(UnitKey.page(_h, 3))]);
    final pageRead = rig.last(_h);
    expect((pageRead.from, pageRead.lines), (81, 36));
    rig.reply(tailRead);
    expect(rig.held(const UnitKey.page(_h, 3)), isNot(contains(117)));
    expect(rig.last(_h), same(pageRead), reason: 'no read of 117 to 120');
    rig.drain();
    expect(rig.span(rig.last(_h)), (117, 120));
    expect(rig.held(const UnitKey.page(_h, 3)), _lines(81, 120));
    expect(rig.peakCredits, lessThanOrEqualTo(4));
  });

  test('Fold while the page read is held', () {
    final rig = _rig(120);
    rig.view(const [ViewUnit(UnitKey.page(_h, 3))]);
    final pageRead = rig.last(_h);
    rig.view(const [ViewUnit(_tail)]);
    expect(rig.last(_h), same(pageRead), reason: 'no tail read yet');
    rig.reply(pageRead);
    expect(rig.held(_tail), isEmpty, reason: 'page reply dropped');
    rig.drain();
    expect(rig.held(_tail), _lines(117, 120));
    expect(rig.loader.inFlight + rig.loader.staged, 0);
  });

  test('Fold to a tail that straddles a held page read', () {
    final rig = _rig(122);
    rig.view(const [ViewUnit(UnitKey.page(_h, 3))]);
    final pageRead = rig.last(_h);
    expect(rig.span(pageRead), (81, 120));
    rig.view(const [ViewUnit(_tail)]);
    expect(rig.last(_h), same(pageRead), reason: 'no read yet');
    rig.reply(pageRead);
    expect(rig.held(_tail), isEmpty);
    expect(rig.span(rig.last(_h)).$1, 119, reason: 'read from 119 first');
    final mark = rig.returned[_h]!.length;
    rig.drain();
    expect(rig.held(_tail), _lines(119, 122));
    expect(rig.returned[_h]!.skip(mark), _lines(119, 122));
    expect(rig.peakCharge, lessThanOrEqualTo(cacheCap));
  });

  for (final pageFirst in [true, false]) {
    test('Fold while a page read covers the tail\'s end', () {
      final (rig, held) = _endPageHeld();
      rig.view(const [ViewUnit(_tail)]);
      final first = rig.last(_h);
      expect((first.from, first.lines), (119, 2));
      if (pageFirst) {
        rig.reply(held);
        expect(rig.held(_tail), isEmpty);
        expect(rig.last(_h), same(first), reason: '121 waits for 119');
        rig.reply(first);
      } else {
        rig.reply(first);
        expect(rig.held(_tail), [119, 120]);
        expect(rig.last(_h), same(first), reason: '121 waits for the page');
        rig.reply(held);
      }
      final rest = rig.last(_h);
      expect(rig.span(rest), (121, 122));
      rig.drain();
      expect(rig.held(_tail), _lines(119, 122));
      expect(rig.peakCredits, lessThanOrEqualTo(4));
    });
  }

  for (final unrelatedFirst in [true, false]) {
    test('Fold while every credit is held', () {
      const others = ['r/0000000000b1', 'r/0000000000c1', 'r/0000000000d1'];
      final (rig, held) = _endPageHeld(others: others);
      expect(rig.outstanding, hasLength(4));
      rig.view([
        const ViewUnit(_tail),
        for (final o in others) ViewUnit(UnitKey.tail(o)),
      ]);
      expect(rig.outstanding, hasLength(4), reason: 'no fifth read');
      if (unrelatedFirst) {
        rig.reply(rig.outstanding.values.firstWhere((r) => r.handle != _h));
        final first = rig.last(_h);
        expect((first.from, first.lines), (119, 2));
        rig.reply(first);
        expect(rig.last(_h), same(first), reason: 'waits for the page');
        rig.reply(held);
        expect(rig.span(rig.last(_h)), (121, 122));
      } else {
        rig.reply(held);
        final first = rig.last(_h);
        expect((first.from, first.lines), (-4, 4));
      }
      rig.drain();
      expect(rig.held(_tail), _lines(119, 122));
      expect(rig.loader.inFlight + rig.loader.staged, 0);
      expect(rig.peakCredits, lessThanOrEqualTo(4));
    });
  }
}
