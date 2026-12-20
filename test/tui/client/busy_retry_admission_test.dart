/// terminal-client → Busy retry admission.
library;

import 'package:kehai/src/tui/model/result_loader.dart';
import 'package:test/test.dart';

import 'loader_rig.dart';

const _a = 'r/0000000000a1';
const _f = 'r/0000000000f1';
const _z = 'r/0000000000c1';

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

/// A rig showing [a] first, the filler pages, then [z] last, with
/// [free] charge left once the filler and [z] are held and A refused.
Rig _filled({
  required List<String> a,
  required UnitKey aKey,
  required List<String> z,
  required int zCharge,
  required int free,
}) {
  final rig = Rig()
    ..content[_a] = a
    ..content[_f] = _filler(cacheCap - free - zCharge)
    ..content[_z] = z;
  rig.view([
    ViewUnit(aKey),
    const ViewUnit(UnitKey.page(_f, 1)),
    const ViewUnit(UnitKey.page(_f, 2)),
    const ViewUnit(UnitKey.tail(_z)),
  ]);
  rig.busy(rig.last(_a));
  rig.drain();
  expect(rig.loader.charge, cacheCap - free);
  return rig;
}

void main() {
  test('Earlier unit retried after later units fill the cache', () {
    const tailZ = UnitKey.tail(_z);
    final rig = _filled(
      a: [lineCharged(60 * kib - unitCharge)],
      aKey: const UnitKey.tail(_a),
      z: [
        lineCharged(10 * kib - unitCharge),
        lineCharged(10 * kib),
        lineCharged(10 * kib),
        lineCharged(15 * kib),
      ],
      zCharge: 45 * kib,
      free: 30 * kib,
    );
    final filler = [
      rig.held(const UnitKey.page(_f, 1)),
      rig.held(const UnitKey.page(_f, 2)),
    ];
    rig.at(const Duration(seconds: 1));
    rig.drain();
    expect(rig.held(const UnitKey.tail(_a)), [1]);
    expect(rig.held(tailZ), [1]);
    expect(rig.loader.shown(tailZ)!.notLoaded, isTrue);
    expect([
      rig.held(const UnitKey.page(_f, 1)),
      rig.held(const UnitKey.page(_f, 2)),
    ], filler);
    expect(rig.readsOf(_z), hasLength(1), reason: 'Z not read again');
    expect(rig.peakCharge, lessThanOrEqualTo(cacheCap));
    expect(rig.peakCredits, lessThanOrEqualTo(4));
  });

  test('Retry removes a whole later unit', () {
    const tailZ = UnitKey.tail(_z);
    final rig = _filled(
      a: [lineCharged(60 * kib - unitCharge)],
      aKey: const UnitKey.tail(_a),
      z: [lineCharged(35 * kib - unitCharge)],
      zCharge: 35 * kib,
      free: 30 * kib,
    );
    rig.at(const Duration(seconds: 1));
    rig.drain();
    expect(rig.held(const UnitKey.tail(_a)), [1]);
    expect(rig.held(tailZ), isEmpty);
    expect(rig.loader.shown(tailZ)!.notLoaded, isTrue);
    rig.at(const Duration(seconds: 5));
    expect(rig.readsOf(_z), hasLength(1), reason: 'not read again');
  });

  /// A's folded tail of four 10 KiB lines refused, Z the tail of a
  /// 4-line result charged 5, 5, 19 and 19 KiB, 2 KiB free.
  Rig splitTail() => _filled(
    a: [
      for (var i = 1; i <= 116; i++) 'x',
      lineCharged(10 * kib - unitCharge),
      ...List.filled(3, lineCharged(10 * kib)),
    ],
    aKey: const UnitKey.tail(_a),
    z: [
      lineCharged(5 * kib - unitCharge),
      lineCharged(5 * kib),
      lineCharged(19 * kib),
      lineCharged(19 * kib),
    ],
    zCharge: 48 * kib,
    free: 2 * kib,
  );

  void expectSplitEnd(Rig rig) {
    expect(rig.held(const UnitKey.tail(_a)), [117, 118, 119, 120]);
    expect(rig.held(const UnitKey.tail(_z)), [1, 2]);
    expect(rig.loader.shown(const UnitKey.tail(_z))!.notLoaded, isTrue);
    expect(rig.peakCharge, lessThanOrEqualTo(cacheCap));
    expect(rig.peakCredits, lessThanOrEqualTo(4));
  }

  test('Retried tail split across four replies', () {
    final rig = splitTail();
    rig.at(const Duration(seconds: 1));
    rig.drain(max: 1);
    expect(rig.readsOf(_a).skip(1), hasLength(4), reason: 'four replies');
    expectSplitEnd(rig);
  });

  test('Same retried tail in one reply', () {
    final rig = splitTail();
    rig.at(const Duration(seconds: 1));
    rig.drain();
    expect(rig.readsOf(_a).skip(1), hasLength(1), reason: 'one reply');
    expectSplitEnd(rig);
  });
}
