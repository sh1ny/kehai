/// terminal-client → Busy recovery from the admission start.
library;

import 'package:kehai/src/tui/model/result_loader.dart';
import 'package:test/test.dart';

import 'loader_rig.dart';

const _a = 'r/0000000000a1';
const _p = 'r/0000000000b1';

List<int> _lines(int from, int to) => [for (var l = from; l <= to; l++) l];

const _ms = Duration(milliseconds: 1);

void main() {
  test('Admission start moves inside a refused continuation', () {
    const page = UnitKey.page(_p, 1);
    const tailA = UnitKey.tail(_a);
    final rig = Rig()
      ..content[_a] = [lineCharged(50000 - unitCharge), lineCharged(50000)]
      ..content[_p] = List.filled(40, del(60000));
    // Time 0 of the scenario is 10 s on the rig's clock; A was refused
    // at 9.2 s, so its retry falls at 200 ms.
    rig.at(_ms * 9200);
    rig.view(const [ViewUnit(tailA), ViewUnit(page)]);
    rig.busy(rig.last(_a));
    final from31 = rig.until(_p, 31);
    expect(rig.held(page), _lines(1, 30));
    rig.at(_ms * 10000);
    rig.busy(from31);
    final mark = rig.sent.length;
    rig.at(_ms * 10200);
    rig.drain();
    expect(rig.held(tailA), [1, 2]);
    expect(rig.held(page), _lines(1, 29), reason: 'prefix trimmed');
    rig.at(_ms * 10500);
    rig.view(const [
      ViewUnit(tailA),
      ViewUnit(page, firstVisible: 35),
    ], width: 60);
    rig.drain();
    expect(rig.held(page), isEmpty, reason: 'start moved to 35');
    expect(rig.loader.shown(page)!.earlierNotLoaded, isTrue);
    rig.at(_ms * 10999);
    for (final r in rig.sent.skip(mark).where((r) => r.handle == _p)) {
      expect(rig.span(r).$2, lessThan(31), reason: '$r before 1,000 ms');
    }
    rig.at(_ms * 11000);
    final recovery = rig.last(_p);
    expect((recovery.from, recovery.lines), (35, 6));
    expect(recovery.at, _ms * 11000);
    rig.drain();
    expect(rig.held(page), _lines(35, 40));
    expect(rig.loader.inFlight + rig.loader.staged, 0);
    expect(rig.peakCredits, lessThanOrEqualTo(4));
    expect(rig.peakCharge, lessThanOrEqualTo(cacheCap));
  });
}
