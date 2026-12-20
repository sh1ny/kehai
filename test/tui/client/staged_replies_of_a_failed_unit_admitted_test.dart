/// terminal-client → Staged replies of a failed unit admitted.
library;

import 'package:kehai/src/tui/model/result_loader.dart';
import 'package:test/test.dart';

import 'loader_rig.dart';

const _a = 'r/0000000000a1';
const _b = 'r/0000000000b1';
const _f = 'r/0000000000f1';
const _tailB = UnitKey.tail(_b);
const _timedOut = 'result read timed out';

/// F's two pages leave 100 KiB of charge; A will be charged 60 KiB in
/// one reply and B's first two lines 35 KiB each.
Rig _rig() {
  final rig = Rig()
    ..content[_f] = [lineCharged(51174), ...List.filled(79, lineCharged(51142))]
    ..content[_a] = [lineCharged(60 * kib - unitCharge)]
    ..content[_b] = [
      lineCharged(35 * kib - unitCharge),
      lineCharged(35 * kib),
      'third',
    ];
  rig.view(const [
    ViewUnit(UnitKey.page(_f, 1)),
    ViewUnit(UnitKey.page(_f, 2)),
    ViewUnit(UnitKey.tail(_a)),
    ViewUnit(_tailB),
  ]);
  final readA = rig.last(_a);
  rig.drain(hold: {readA, rig.last(_b)});
  expect(rig.loader.charge, cacheCap - 100 * kib);
  return rig;
}

void _expectEnd(Rig rig) {
  expect(rig.held(const UnitKey.tail(_a)), [1]);
  expect(rig.held(_tailB), [1]);
  final shown = rig.loader.shown(_tailB)!;
  expect(shown.notLoaded, isTrue);
  expect(shown.failure, isNull, reason: 'no failure marker');
  expect(rig.loader.charge, cacheCap - 5 * kib);
  expect(rig.loader.inFlight + rig.loader.staged, 0);
}

void main() {
  test("Failed unit's staged lines exceed the cache", () {
    final rig = _rig();
    final readA = rig.last(_a);
    rig.reply(rig.last(_b), max: 1);
    rig.reply(rig.last(_b), max: 1);
    expect(rig.loader.staged, 2);
    rig.error(rig.last(_b), _timedOut);
    rig.reply(readA);
    _expectEnd(rig);
  });

  test('Same overflow when the failure arrives after A', () {
    final rig = _rig();
    final readA = rig.last(_a);
    rig.reply(rig.last(_b), max: 1);
    rig.reply(rig.last(_b), max: 1);
    final third = rig.last(_b);
    rig.reply(readA);
    rig.error(third, _timedOut);
    _expectEnd(rig);
  });
}
