/// terminal-client → Read orphaned by same-view trimming.
library;

import 'package:kehai/src/tui/model/result_loader.dart';
import 'package:test/test.dart';

import 'loader_rig.dart';

const _a = 'r/0000000000a1';
const _b = 'r/0000000000b1';
const _f = 'r/0000000000f1';
const _page = UnitKey.page(_b, 1);
const _ms = Duration(milliseconds: 1);

List<int> _lines(int from, int to) => [for (var l = from; l <= to; l++) l];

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

/// A first, the filler, then B's page; B's lines 1 to 10 (70,496 with
/// the unit) leave 1,000 free, and A's reply (36,020) trims B to 1 to 5.
Rig _rig() {
  final rig = Rig()
    ..content[_a] = [lineCharged(36020 - unitCharge)]
    ..content[_f] = _filler(cacheCap - 1000 - 70496)
    ..content[_b] = [
      ...List.filled(11, ascii(6000)),
      ...List.filled(29, ascii(1000)),
    ];
  rig.view(const [
    ViewUnit(UnitKey.tail(_a)),
    ViewUnit(UnitKey.page(_f, 1)),
    ViewUnit(UnitKey.page(_f, 2)),
    ViewUnit(_page),
  ]);
  return rig;
}

void main() {
  test('Retry in flight when its prefix is trimmed', () {
    final rig = _rig();
    rig.busy(rig.last(_a));
    final from11 = rig.until(_b, 11, max: 400);
    rig.at(_ms * 200);
    rig.busy(from11);
    rig.drain();
    expect(rig.held(_page), _lines(1, 10));
    rig.at(_ms * 1000);
    final retryA = rig.last(_a);
    rig.at(_ms * 1200);
    final retry = rig.last(_b);
    expect(rig.span(retry), (11, 40));
    rig.reply(retryA);
    expect(rig.held(_page), _lines(1, 5), reason: 'trimmed by A');
    final reads = rig.readsOf(_b).length;
    final credits = rig.loader.inFlight;
    rig.reply(retry);
    expect(rig.loader.inFlight, credits - 1);
    expect(rig.held(_page), _lines(1, 5), reason: 'reply discarded');
    rig.at(_ms * 5000);
    expect(rig.readsOf(_b), hasLength(reads), reason: 'no read of B');
    expect(rig.loader.shown(_page)!.notLoaded, isTrue);
  });

  test('Ordinary continuation in flight when its prefix is trimmed', () {
    final rig = _rig();
    rig.busy(rig.last(_a));
    final from11 = rig.until(_b, 11, max: 400);
    rig.drain(hold: {from11});
    expect(rig.held(_page), _lines(1, 10));
    rig.at(_ms * 1000);
    rig.drain(hold: {from11});
    expect(rig.held(_page), _lines(1, 5), reason: 'trimmed by A');
    final reads = rig.readsOf(_b).length;
    rig.reply(from11);
    expect(rig.held(_page), _lines(1, 5), reason: 'reply discarded');
    expect(rig.loader.inFlight + rig.loader.staged, 0);
    rig.at(_ms * 5000);
    expect(rig.readsOf(_b), hasLength(reads), reason: 'no further read');
  });
}
