/// terminal-client → Failed continuation settlement.
library;

import 'package:kehai/src/tui/model/result_loader.dart';
import 'package:test/test.dart';

import 'loader_rig.dart';

const _a = 'r/0000000000a1';
const _b = 'r/0000000000b1';
const _page = UnitKey.page(_b, 1);
const _timedOut = 'result read timed out';

List<int> _lines(int from, int to) => [for (var l = from; l <= to; l++) l];

/// A and B's page of 6,000-character lines, ten a reply.
Rig _rig() {
  final rig = Rig()
    ..content[_a] = ['a']
    ..content[_b] = List.filled(40, ascii(6000));
  rig.view(const [ViewUnit(UnitKey.tail(_a)), ViewUnit(_page)]);
  return rig;
}

void _expectEnd(Rig rig) {
  expect(rig.held(const UnitKey.tail(_a)), [1]);
  expect(rig.held(_page), _lines(1, 20));
  final shown = rig.loader.shown(_page)!;
  expect(shown.failure, _timedOut);
  expect(shown.notLoaded, isFalse);
  expect(rig.loader.inFlight + rig.loader.staged, 0);
  expect(rig.outstanding, isEmpty, reason: 'no retry');
}

void main() {
  test('Continuation fails behind an outstanding unit', () {
    final rig = _rig();
    final readA = rig.last(_a);
    rig.reply(rig.last(_b));
    rig.reply(rig.last(_b));
    expect(rig.loader.staged, 2);
    final from21 = rig.last(_b);
    expect(rig.span(from21).$1, 21);
    expect(rig.loader.inFlight + rig.loader.staged, 4);
    rig.error(from21, _timedOut);
    expect(rig.loader.inFlight + rig.loader.staged, 3);
    expect(rig.held(_page), isEmpty);
    rig.reply(readA);
    _expectEnd(rig);
  });

  test('Same failure after the earlier unit committed', () {
    final rig = _rig();
    rig.reply(rig.last(_a));
    rig.reply(rig.last(_b));
    rig.reply(rig.last(_b));
    expect(rig.held(_page), _lines(1, 20));
    rig.error(rig.last(_b), _timedOut);
    _expectEnd(rig);
  });
}
