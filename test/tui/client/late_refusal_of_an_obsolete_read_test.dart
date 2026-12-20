/// terminal-client → Late refusal of an obsolete read.
library;

import 'package:kehai/src/tui/model/result_loader.dart';
import 'package:test/test.dart';

import 'loader_rig.dart';

const _h = 'r/000000000001';
const _a = 'r/0000000000a1';
const _b = 'r/0000000000b1';
const _ms = Duration(milliseconds: 1);

List<int> _lines(int from, int to) => [for (var l = from; l <= to; l++) l];

/// A rig whose 120-line result [_h] of one-character lines has a total
/// the client learnt from its first page; the rig's clock is at 10 s,
/// time 0 of the scenarios.
Rig _rig() {
  final rig = Rig()..content[_h] = List.filled(120, 'a');
  rig.view(const [ViewUnit(UnitKey.page(_h, 1))]);
  rig.drain();
  rig.view(const []);
  rig.at(_ms * 10000);
  return rig;
}

/// The reads of [handle] sent from position [since] before [before]
/// whose span overlaps [from] to [to].
List<Sent> _readsBefore(
  Rig rig,
  String handle,
  int since,
  Duration before,
  int from,
  int to,
) => [
  for (final r in rig.sent.skip(since))
    if (r.handle == handle &&
        r.at < before &&
        rig.span(r).$1 <= to &&
        rig.span(r).$2 >= from)
      r,
];

void main() {
  test('Page refusal arrives after folding', () {
    final rig = _rig();
    const tail = UnitKey.tail(_h);
    rig.view(const [ViewUnit(UnitKey.page(_h, 3))]);
    final pageRead = rig.last(_h);
    final mark = rig.sent.length;
    rig.at(_ms * 10100);
    rig.view(const [ViewUnit(tail)]);
    rig.at(_ms * 10200);
    rig.busy(pageRead);
    expect(rig.loader.inFlight, 0, reason: 'the old credit released');
    rig.at(_ms * 11199);
    expect(_readsBefore(rig, _h, mark, _ms * 11200, 117, 120), isEmpty);
    rig.at(_ms * 11200);
    expect(rig.sent.skip(mark), hasLength(1), reason: 'one tail read');
    rig.drain();
    expect(rig.held(tail), _lines(117, 120));
  });

  test('Tail refusal arrives after unfolding', () {
    final rig = _rig();
    const page = UnitKey.page(_h, 3);
    rig.view(const [ViewUnit(UnitKey.tail(_h))]);
    final tailRead = rig.last(_h);
    final mark = rig.sent.length;
    rig.at(_ms * 10100);
    rig.view(const [ViewUnit(page)]);
    final head = rig.last(_h);
    expect(rig.span(head), (81, 116));
    rig.at(_ms * 10200);
    rig.busy(tailRead);
    expect(rig.loader.inFlight, 1, reason: 'the old credit released');
    rig.reply(head);
    rig.at(_ms * 11199);
    expect(_readsBefore(rig, _h, mark, _ms * 11200, 117, 120), isEmpty);
    rig.at(_ms * 11200);
    expect(rig.span(rig.last(_h)), (117, 120));
    rig.drain();
    expect(rig.held(page), _lines(81, 120));
  });

  test('Orphan refusal arrives after the start move', () {
    const pageA = UnitKey.page(_a, 1);
    const pageB = UnitKey.page(_b, 1);
    final rig = Rig()
      ..content[_a] = [...List.filled(31, del(60000)), ...List.filled(9, 'a')]
      ..content[_b] = List.filled(40, del(6000));
    rig.at(_ms * 9000);
    rig.view(const [ViewUnit(pageA, firstVisible: 35), ViewUnit(pageB)]);
    rig.busy(rig.last(_a));
    rig.reply(rig.last(_b));
    final from11 = rig.last(_b);
    rig.at(_ms * 10000);
    final from31 = rig.until(_a, 31, hold: {from11});
    expect(rig.held(pageB), _lines(1, 6));
    rig.reply(from31);
    final recovery = rig.last(_b);
    expect(rig.span(recovery), (7, 10));
    rig.reply(recovery);
    final mark = rig.sent.length;
    rig.at(_ms * 10200);
    final credits = rig.loader.inFlight;
    rig.busy(from11);
    expect(rig.loader.inFlight, credits - 1, reason: 'released once');
    rig.at(_ms * 11199);
    expect(_readsBefore(rig, _b, mark, _ms * 11200, 11, 40), isEmpty);
    rig.at(_ms * 11200);
    final from11Again = [
      for (final r in rig.sent.skip(mark))
        if (r.handle == _b && rig.span(r).$1 == 11) r,
    ];
    expect(from11Again, hasLength(1));
    expect(from11Again.single.at, _ms * 11200);
    rig.drain();
    expect(rig.held(pageB), _lines(1, 40));
    expect(rig.peakCredits, lessThanOrEqualTo(4));
    expect(rig.peakCharge, lessThanOrEqualTo(cacheCap));
  });

  test('Late refusal after a staged predecessor is dropped by scrolling', () {
    const tail = UnitKey.tail(_b);
    final rig = Rig()
      ..content[_a] = ['a']
      ..content[_b] = [
        for (var i = 1; i <= 116; i++) 'x',
        ...List.filled(4, ascii(40 * kib)),
      ];
    rig.at(_ms * 10000);
    rig.view(const [ViewUnit(UnitKey.tail(_a)), ViewUnit(tail)]);
    final readA = rig.last(_a);
    rig.reply(rig.last(_b));
    expect(rig.loader.staged, 1, reason: '117 staged');
    final from118 = rig.last(_b);
    rig.view(const [
      ViewUnit(tail),
      ViewUnit(UnitKey.tail(_a)),
      ViewUnit(tail),
    ]);
    expect(rig.loader.staged, 0);
    final replacement = rig.last(_b);
    expect((replacement.from, replacement.lines), (117, 1));
    final mark = rig.sent.length;
    rig.at(_ms * 10200);
    rig.busy(from118);
    rig.at(_ms * 10300);
    rig.reply(replacement);
    expect(rig.held(tail), [117]);
    rig.at(_ms * 11199);
    expect(_readsBefore(rig, _b, mark, _ms * 11200, 118, 120), isEmpty);
    rig.at(_ms * 11200);
    final continuations = [
      for (final r in rig.sent.skip(mark))
        if (r.handle == _b) r,
    ];
    expect(continuations, hasLength(1));
    expect(rig.span(continuations.single).$1, 118);
    rig.reply(readA);
    rig.drain();
    expect(rig.held(tail), _lines(117, 120));
    expect(rig.peakCredits, lessThanOrEqualTo(4));
  });
}
