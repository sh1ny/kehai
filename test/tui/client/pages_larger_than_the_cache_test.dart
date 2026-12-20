/// terminal-client → Pages larger than the cache.
library;

import 'package:kehai/src/tui/model/result_loader.dart';
import 'package:test/test.dart';

import 'loader_rig.dart';

const _h = 'r/000000000001';
const _page = UnitKey.page(_h, 1);
const _del = 136864;

/// A 40-line page of 60,000 DEL characters a line, one line per reply.
Rig _delPage() => Rig()..content[_h] = List.filled(40, del(60000));

List<int> _lines(int from, int to) => [for (var l = from; l <= to; l++) l];

/// The reads of [rig] sent from position [since] whose span includes
/// [line].
List<Sent> _covering(Rig rig, int line, {int since = 0}) => [
  for (final r in rig.sent.skip(since))
    if (r.handle == _h && rig.span(r).$1 <= line && line <= rig.span(r).$2) r,
];

void main() {
  test('Page of DEL lines with a cold cache', () {
    expect(chargeOf(del(60000), 100), _del);
    final rig = _delPage();
    rig.view(const [ViewUnit(_page, firstVisible: 35)]);
    rig.drain();
    expect(rig.held(_page), _lines(35, 40));
    expect(rig.loader.shown(_page)!.earlierNotLoaded, isTrue);
    expect(rig.returned[_h], [..._lines(1, 31), ..._lines(35, 40)]);
    expect(rig.loader.charge, 256 + 6 * _del);
    rig.expectNoRangeReadTwice(_h);
    expect(rig.peakCredits, lessThanOrEqualTo(4));
    expect(rig.peakCharge, lessThanOrEqualTo(cacheCap));
  });

  test('Scrolling inside the large page', () {
    final rig = _delPage();
    rig.view(const [ViewUnit(_page, firstVisible: 35)]);
    rig.drain();
    rig.view(const [ViewUnit(_page, firstVisible: 40)]);
    rig.drain();
    expect(rig.held(_page), [40]);
    expect(rig.loader.shown(_page)!.earlierNotLoaded, isTrue);
    rig.view(const [ViewUnit(_page)]);
    rig.drain();
    expect(rig.held(_page), _lines(1, 30));
    final shown = rig.loader.shown(_page)!;
    expect(shown.notLoaded, isTrue);
    expect(shown.earlierNotLoaded, isFalse);
  });

  test('Scroll while a read from the moved start is in flight', () {
    final rig = _delPage();
    rig.view(const [ViewUnit(_page, firstVisible: 35)]);
    final from35 = rig.until(_h, 35);
    rig.view(const [ViewUnit(_page)]);
    final from1 = rig.last(_h);
    expect(rig.outstanding.values, containsAll([from35, from1]));
    expect(from1.from, 1);
    expect(rig.span(from1).$2, lessThanOrEqualTo(34));
    rig.reply(from35);
    expect(rig.held(_page), isNot(contains(35)), reason: 'dropped');
    rig.drain();
    expect(rig.readsOf(_h).where((r) => r.from == 35), hasLength(1));
    expect(rig.held(_page), _lines(1, 30));
    expect(rig.peakCredits, lessThanOrEqualTo(4));
  });

  test('Large page shown by two cards', () {
    final rig = _delPage();
    rig.view(const [
      ViewUnit(_page, firstVisible: 35),
      ViewUnit(_page, firstVisible: 1),
    ]);
    rig.drain();
    expect(rig.held(_page), _lines(35, 40));
    expect(rig.loader.charge, 256 + 6 * _del);
    rig.expectNoRangeReadTwice(_h);
  });

  test('Move inside the triggering reply', () {
    final rig = Rig()
      ..content[_h] = [...List.filled(31, del(60000)), ...List.filled(9, 'a')];
    rig.view(const [ViewUnit(_page, firstVisible: 35)]);
    rig.drain();
    final last = rig.readsOf(_h).last;
    expect(rig.span(last).$1, 31, reason: 'the reply from 31 held 31 to 40');
    expect(rig.held(_page), _lines(35, 40));
    expect([for (final r in rig.readsOf(_h)) rig.span(r).$1], _lines(1, 31));
    expect(rig.loader.charge, 256 + 6 * (1 + 64 + 16));
    expect(rig.loader.inFlight + rig.loader.staged, 0);
    expect(rig.peakCredits, lessThanOrEqualTo(4));
    expect(rig.peakCharge, lessThanOrEqualTo(cacheCap));
  });

  test('First visible line does not fit', () {
    final rig = _delPage();
    rig.view(const [ViewUnit(_page, firstVisible: 31)]);
    rig.drain();
    expect(rig.held(_page), _lines(31, 40));
    expect(rig.returned[_h], _lines(1, 40));
    expect(rig.loader.charge, 256 + 10 * _del);
    expect(rig.peakCredits, lessThanOrEqualTo(4));
  });

  test('Start moves inside an obsolete read', () {
    final rig = _delPage();
    rig.view(const [ViewUnit(_page, firstVisible: 35)]);
    final from35 = rig.until(_h, 35);
    final mark = rig.sent.length;
    rig.view(const [ViewUnit(_page, firstVisible: 40)]);
    rig.drain(hold: {from35});
    expect(rig.outstanding.values, [from35]);
    expect(_covering(rig, 40, since: mark), isEmpty, reason: 'no read of 40');
    rig.reply(from35);
    expect(rig.held(_page), isNot(contains(35)));
    rig.drain();
    expect(rig.held(_page), [40]);
    expect(_covering(rig, 40, since: mark), hasLength(1));
    expect(rig.loader.inFlight + rig.loader.staged, 0);
    expect(rig.peakCharge, lessThanOrEqualTo(cacheCap));
  });

  test('Start moves past an obsolete read', () {
    final rig = _delPage();
    rig.view(const [ViewUnit(_page, firstVisible: 35)]);
    final from35 = rig.until(_h, 35);
    rig.view(const [ViewUnit(_page, firstVisible: 32)]);
    final from32 = rig.until(_h, 32, hold: {from35});
    expect(rig.span(from32), (32, 34));
    rig.reply(from35);
    expect(rig.held(_page), isNot(contains(35)), reason: 'discarded');
    rig.view(const [ViewUnit(_page, firstVisible: 40)]);
    final from40 = rig.until(_h, 40, hold: {from32});
    expect(rig.outstanding.values, containsAll([from32, from40]));
    rig.reply(from32);
    expect(rig.held(_page), isNot(contains(32)), reason: 'discarded');
    rig.drain();
    expect(rig.held(_page), [40]);
    expect(rig.loader.inFlight + rig.loader.staged, 0);
    expect(rig.peakCredits, lessThanOrEqualTo(4));
    expect(rig.peakCharge, lessThanOrEqualTo(cacheCap));
  });
}
