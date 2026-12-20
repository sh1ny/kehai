/// terminal-client → Retries end at a view change.
library;

import 'package:kehai/src/tui/model/result_loader.dart';
import 'package:test/test.dart';

import 'loader_rig.dart';

const _a = 'r/0000000000a1';
const _b = 'r/0000000000b1';
const _x = 'r/0000000000e1';
const _y = 'r/0000000000e2';

List<int> _lines(int from, int to) => [for (var l = from; l <= to; l++) l];

const _ms = Duration(milliseconds: 1);

/// A 120-line result ending in four lines of 50 KiB of ASCII.
List<String> _tail() => [
  for (var i = 1; i <= 116; i++) 'x',
  ...List.filled(4, ascii(50 * kib)),
];

/// No read of [rig]'s result [_b] sent before [before] includes line 119
/// or 120, counting reads from position [since].
void _no119Before(Rig rig, Duration before, int since) {
  for (final r in rig.sent.skip(since)) {
    if (r.handle != _b || r.at >= before) continue;
    expect(rig.span(r).$2, lessThan(119), reason: '$r');
  }
}

void main() {
  test('Scroll drops a staged predecessor before the retry', () {
    const page = UnitKey.page(_b, 1);
    final rig = Rig()
      ..content[_a] = ['a']
      ..content[_x] = ['x']
      ..content[_b] = [
        ...List.filled(11, ascii(6000)),
        ...List.filled(29, ascii(1000)),
      ];
    rig.view(const [ViewUnit(UnitKey.tail(_a)), ViewUnit(page)]);
    final readA = rig.last(_a);
    rig.reply(rig.last(_b));
    expect(rig.loader.staged, 1);
    final from11 = rig.last(_b);
    rig.busy(from11);
    rig.at(_ms * 200);
    rig.view(const [
      ViewUnit(UnitKey.tail(_x)),
      ViewUnit(UnitKey.tail(_a)),
      ViewUnit(page),
    ]);
    expect(rig.loader.staged, 0, reason: 'the scroll dropped it');
    final first = rig.last(_b);
    expect(first.from, 1);
    expect(rig.span(first).$2, lessThan(11));
    rig.at(_ms * 1000);
    expect(rig.last(_b), same(first), reason: 'the old timer sent nothing');
    rig.reply(first);
    expect(rig.span(rig.last(_b)).$1, 11, reason: 'after the first is kept');
    rig.reply(readA);
    rig.drain();
    expect(rig.held(page), _lines(1, 40));
    expect(rig.peakCredits, lessThanOrEqualTo(4));
  });

  test('Busy retry dropped after a partly committed tail', () {
    const tail = UnitKey.tail(_b);
    final rig = Rig()
      ..content[_b] = _tail()
      ..content[_x] = ['x']
      ..content[_y] = ['y'];
    rig.view(const [ViewUnit(tail)]);
    rig.reply(rig.last(_b));
    expect(rig.held(tail), [117]);
    final from118 = rig.last(_b);
    rig.view(const [ViewUnit(UnitKey.tail(_x)), ViewUnit(tail)]);
    rig.reply(from118);
    expect(rig.loader.staged, 1);
    final from119 = rig.last(_b);
    final mark = rig.sent.length;
    rig.busy(from119);
    rig.at(_ms * 500);
    rig.view(const [ViewUnit(UnitKey.tail(_y)), ViewUnit(tail)]);
    expect(rig.loader.staged, 0);
    expect(rig.held(tail), [117]);
    final recovery = rig.last(_b);
    expect((recovery.from, recovery.lines), (118, 1));
    expect(recovery.at, _ms * 500);
    rig.reply(recovery);
    rig.at(_ms * 999);
    _no119Before(rig, _ms * 1000, mark);
    rig.at(_ms * 1000);
    rig.drain();
    _no119Before(rig, _ms * 1000, mark);
    expect(rig.held(tail), _lines(117, 120));
    expect(rig.returned[_b]!.where((l) => l == 117), hasLength(1));
    expect(rig.loader.inFlight + rig.loader.staged, 0);
    expect(rig.peakCredits, lessThanOrEqualTo(4));
  });

  test('Busy retry dropped with no prefix kept', () {
    const tail = UnitKey.tail(_b);
    final rig = Rig()
      ..content[_a] = ['a']
      ..content[_b] = _tail()
      ..content[_y] = ['y'];
    rig.view(const [ViewUnit(UnitKey.tail(_a)), ViewUnit(tail)]);
    final readA = rig.last(_a);
    final from119 = rig.until(_b, 119, hold: {readA});
    expect(rig.loader.staged, 2, reason: '117 and 118 staged');
    final mark = rig.sent.length;
    rig.busy(from119);
    rig.at(_ms * 500);
    rig.view(const [
      ViewUnit(UnitKey.tail(_y)),
      ViewUnit(UnitKey.tail(_a)),
      ViewUnit(tail),
    ]);
    expect(rig.loader.staged, 0);
    final recovery = rig.last(_b);
    expect((recovery.from, recovery.lines), (117, 2));
    rig.drain(max: 1, hold: {readA});
    rig.at(_ms * 999);
    _no119Before(rig, _ms * 1000, mark);
    rig.at(_ms * 1000);
    rig.drain();
    _no119Before(rig, _ms * 1000, mark);
    expect(rig.held(tail), _lines(117, 120));
    expect(rig.peakCredits, lessThanOrEqualTo(4));
  });
}
