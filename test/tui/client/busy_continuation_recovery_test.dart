/// terminal-client → Busy continuation recovery.
library;

import 'package:kehai/src/tui/model/result_loader.dart';
import 'package:test/test.dart';

import 'loader_rig.dart';

const _a = 'r/0000000000a1';
const _b = 'r/0000000000b1';
const _c = 'r/0000000000c1';
const _f = 'r/0000000000f1';

List<int> _lines(int from, int to) => [for (var l = from; l <= to; l++) l];

/// A 40-line page whose first reply holds exactly lines 1 to 10 and
/// whose continuation from line 11 fits one reply.
List<String> _page() => [
  ...List.filled(11, ascii(6000)),
  ...List.filled(29, ascii(1000)),
];

/// A 120-line result ending in four lines of [kibs] KiB of ASCII.
List<String> _tail(int kibs) => [
  for (var i = 1; i <= 116; i++) 'x',
  ...List.filled(4, ascii(kibs * kib)),
];

/// Two pages of [_f] whose lines take [charge] in all, with both unit
/// charges, one line of about 50 KiB a reply.
List<String> _filler(int charge) {
  final lines = charge - 2 * unitCharge;
  final each = lines ~/ 80;
  return [
    lineCharged(lines - 79 * each),
    ...List.filled(79, lineCharged(each)),
  ];
}

const _fillerView = [
  ViewUnit(UnitKey.page(_f, 1)),
  ViewUnit(UnitKey.page(_f, 2)),
];

const _ms = Duration(milliseconds: 1);

void main() {
  test('Busy continuation of an unfolded page', () {
    const page = UnitKey.page(_b, 1);
    final rig = Rig()..content[_b] = _page();
    rig.view(const [ViewUnit(page)]);
    rig.reply(rig.last(_b));
    expect(rig.held(page), _lines(1, 10));
    rig.busy(rig.last(_b));
    expect(rig.held(page), _lines(1, 10));
    expect(rig.loader.shown(page)!.failure, isNull);
    rig.at(_ms * 999);
    expect(rig.outstanding, isEmpty);
    rig.at(_ms * 1000);
    final retry = rig.last(_b);
    expect((retry.from, retry.lines), (11, 30));
    rig.drain();
    expect(rig.held(page), _lines(1, 40));
    rig.expectNoRangeReadTwice(_b);
  });

  test('Busy continuation of a folded tail', () {
    const tail = UnitKey.tail(_b);
    final rig = Rig()..content[_b] = _tail(40);
    rig.view(const [ViewUnit(tail)]);
    rig.reply(rig.last(_b));
    expect(rig.held(tail), [117]);
    rig.busy(rig.last(_b));
    expect(rig.held(tail), [117]);
    rig.at(_ms * 1000);
    final retry = rig.last(_b);
    expect((retry.from, retry.lines), (118, 3));
    rig.drain();
    expect(rig.held(tail), _lines(117, 120));
  });

  test('Busy continuation behind an earlier unit', () {
    const page = UnitKey.page(_b, 1);
    final rig = Rig()
      ..content[_a] = ['a']
      ..content[_b] = _page();
    rig.view(const [ViewUnit(UnitKey.tail(_a)), ViewUnit(page)]);
    final readA = rig.last(_a);
    rig.reply(rig.last(_b));
    expect(rig.loader.staged, 1);
    rig.busy(rig.last(_b));
    expect(rig.loader.staged, 1, reason: 'the staged reply keeps its credit');
    rig.at(_ms * 1000);
    final retry = rig.last(_b);
    expect((retry.from, retry.lines), (11, 30));
    rig.reply(retry);
    expect(rig.held(page), isEmpty, reason: 'A still held');
    rig.reply(readA);
    expect(rig.held(const UnitKey.tail(_a)), [1]);
    expect(rig.held(page), _lines(1, 40));
    rig.expectNoRangeReadTwice(_b);
    expect(rig.peakCredits, lessThanOrEqualTo(4));
  });

  test('Retry cancelled after its prefix is trimmed', () {
    const page = UnitKey.page(_b, 1);
    // B's lines 1 to 10 take 70,496 with the unit; 1,000 is left free,
    // and A's reply (36,020) needs five of B's lines trimmed.
    final rig = Rig()
      ..content[_a] = [lineCharged(36020 - unitCharge)]
      ..content[_f] = _filler(cacheCap - 1000 - 70496)
      ..content[_b] = _page();
    rig.view(const [
      ViewUnit(UnitKey.tail(_a)),
      ..._fillerView,
      ViewUnit(page),
    ]);
    rig.busy(rig.last(_a));
    final continuation = rig.until(_b, 11, max: 400);
    rig.at(_ms * 500);
    rig.busy(continuation);
    rig.drain();
    expect(rig.held(page), _lines(1, 10));
    expect(rig.loader.charge, cacheCap - 1000);
    rig.at(_ms * 1000);
    rig.drain();
    expect(rig.held(page), _lines(1, 5), reason: 'trimmed by A');
    final readsOfB = rig.readsOf(_b).length;
    rig.at(_ms * 1500);
    rig.at(_ms * 5000);
    expect(rig.readsOf(_b), hasLength(readsOfB), reason: 'timer cancelled');
    expect(rig.loader.shown(page)!.notLoaded, isTrue);
  });

  test('Busy continuation does not hold back later units', () {
    const page = UnitKey.page(_a, 1);
    final rig = Rig()
      ..content[_a] = _page()
      ..content[_b] = ['b']
      ..content[_c] = ['c'];
    rig.view(const [
      ViewUnit(page),
      ViewUnit(UnitKey.tail(_b)),
      ViewUnit(UnitKey.tail(_c)),
    ]);
    rig.reply(rig.last(_a));
    rig.reply(rig.last(_b));
    rig.reply(rig.last(_c));
    expect(rig.loader.staged, 2);
    rig.busy(rig.last(_a));
    expect(rig.held(page), _lines(1, 10));
    expect(rig.loader.shown(page)!.notLoaded, isTrue);
    expect(rig.held(const UnitKey.tail(_b)), [1]);
    expect(rig.held(const UnitKey.tail(_c)), [1]);
    rig.at(_ms * 1000);
    rig.busy(rig.last(_a));
    rig.at(_ms * 2000);
    rig.busy(rig.last(_a));
    rig.at(_ms * 3000);
    final retry = rig.last(_a);
    expect((retry.from, retry.lines), (11, 30));
    rig.drain();
    expect(rig.held(page), _lines(1, 40));
    expect(rig.peakCredits, lessThanOrEqualTo(4));
  });

  test('Trimmed tail recovered before the busy deadline', () {
    const tail = UnitKey.tail(_b);
    const tailA = UnitKey.tail(_a);
    final line = chargeOf(ascii(50 * kib), 100);
    // B's 117 and 118 held, 1,000 free; A's reply needs 118 trimmed.
    final rig = Rig()
      ..content[_a] = [lineCharged(1000 + line - 100 - unitCharge)]
      ..content[_f] = _filler(cacheCap - 1000 - unitCharge - 2 * line)
      ..content[_b] = _tail(50);
    rig.at(_ms * 9200);
    rig.view(const [ViewUnit(tailA), ..._fillerView, ViewUnit(tail)]);
    rig.busy(rig.last(_a));
    final from119 = rig.until(_b, 119);
    rig.at(_ms * 10000);
    rig.busy(from119);
    rig.drain();
    expect(rig.held(tail), [117, 118]);
    expect(rig.loader.charge, cacheCap - 1000);
    rig.at(_ms * 10200);
    rig.drain();
    expect(rig.held(tailA), [1]);
    expect(rig.held(tail), [117], reason: 'trimmed by A');
    final mark = rig.sent.length;
    rig.at(_ms * 10500);
    rig.view(const [ViewUnit(tailA), ViewUnit(tail)]);
    final recovery = rig.last(_b);
    expect((recovery.from, recovery.lines), (118, 1));
    expect(recovery.at, _ms * 10500);
    rig.reply(recovery);
    expect(rig.sent.skip(mark).where((r) => r.handle == _b), [recovery]);
    rig.at(_ms * 10999);
    expect(rig.last(_b), same(recovery), reason: 'no 119 before 1 s');
    rig.at(_ms * 11000);
    expect(rig.span(rig.last(_b)).$1, 119);
    rig.drain();
    expect(rig.held(tail), _lines(117, 120));
    expect(rig.returned[_b]!.where((l) => l == 117), hasLength(1));
    expect(rig.peakCredits, lessThanOrEqualTo(4));
  });
}
