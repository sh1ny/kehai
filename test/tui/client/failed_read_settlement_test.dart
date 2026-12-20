/// terminal-client → Failed read settlement.
library;

import 'package:kehai/src/tui/model/result_loader.dart';
import 'package:test/test.dart';

import 'loader_rig.dart';

const _ms = Duration(milliseconds: 1);
const _timedOut = 'result read timed out';
const _busy = 'busy: too many result reads';

String _handle(int i) => 'r/${i.toRadixString(16).padLeft(12, '0')}';

/// A rig with results 1 to [n], four short lines each.
Rig _rig(int n) {
  final rig = Rig();
  for (var i = 1; i <= n; i++) {
    rig.content[_handle(i)] = List.filled(4, 'line $i');
  }
  return rig;
}

List<ViewUnit> _tails(Iterable<int> ids) => [
  for (final i in ids) ViewUnit(UnitKey.tail(_handle(i))),
];

void main() {
  test('Stalled head read with three staged successes', () {
    final rig = _rig(4);
    rig.view(_tails([1, 2, 3, 4]));
    final head = rig.last(_handle(1));
    for (var i = 2; i <= 4; i++) {
      rig.reply(rig.last(_handle(i)));
    }
    expect(rig.loader.staged, 3);
    rig.error(head, _timedOut);
    final shown = rig.loader.shown(UnitKey.tail(_handle(1)))!;
    expect(shown.failure, _timedOut);
    expect(shown.lines, isEmpty);
    for (var i = 2; i <= 4; i++) {
      expect(rig.held(UnitKey.tail(_handle(i))), [1, 2, 3, 4]);
    }
    expect(rig.loader.inFlight + rig.loader.staged, 0);
  });

  test('Busy refusal while reads are stalled', () {
    final rig = _rig(5);
    rig.view(_tails([1, 2, 3, 4]));
    for (var i = 1; i <= 4; i++) {
      rig.error(rig.last(_handle(i)), _timedOut);
    }
    rig.view(_tails([1, 2, 3, 4, 5]));
    final fifth = rig.last(_handle(5));
    rig.busy(fifth);
    expect(rig.loader.shown(UnitKey.tail(_handle(5)))!.failure, _busy);
    rig.at(_ms * 999);
    expect(rig.last(_handle(5)), same(fifth));
    rig.at(_ms * 1000);
    expect(rig.readsOf(_handle(5)), hasLength(2), reason: 'retried at 1 s');
    for (var i = 1; i <= 4; i++) {
      expect(rig.readsOf(_handle(i)), hasLength(1), reason: 'no retry');
    }
    rig.drain();
    expect(rig.held(UnitKey.tail(_handle(5))), [1, 2, 3, 4]);
  });

  test('Repeated view changes before the backoff ends', () {
    final rig = _rig(3);
    rig.view(_tails([1]));
    final first = rig.last(_handle(1));
    rig.busy(first);
    for (final (t, ids) in [
      (50, [1, 2]),
      (300, [1, 3]),
      (700, [1, 2, 3]),
    ]) {
      rig.at(_ms * t);
      rig.view(_tails(ids));
      rig.drain();
      expect(rig.readsOf(_handle(1)), [first], reason: 'none at $t ms');
    }
    rig.at(_ms * 1000);
    expect(rig.readsOf(_handle(1)), hasLength(2), reason: 'one retry');
    rig.drain();
    expect(rig.readsOf(_handle(1)), hasLength(2));
    expect(rig.held(UnitKey.tail(_handle(1))), [1, 2, 3, 4]);
  });

  test('Busy deadline while all credits are held', () {
    final rig = _rig(5);
    rig.view(_tails([1, 2, 3, 4, 5]));
    rig.busy(rig.last(_handle(1)));
    expect(rig.last(_handle(5)), isNotNull, reason: 'the credit went on');
    final obsolete = rig.last(_handle(5));
    rig.at(_ms * 500);
    rig.view(_tails([1, 2, 3, 4]));
    rig.at(_ms * 1000);
    expect(rig.readsOf(_handle(1)), hasLength(1), reason: 'no fifth read');
    expect(rig.outstanding, hasLength(4));
    rig.at(_ms * 1200);
    rig.reply(obsolete);
    final retries = rig.readsOf(_handle(1)).skip(1).toList();
    expect(retries, hasLength(1));
    expect(retries.single.at, _ms * 1200);
    rig.drain();
    expect(rig.readsOf(_handle(1)), hasLength(2));
    expect(rig.held(UnitKey.tail(_handle(1))), [1, 2, 3, 4]);
    expect(rig.peakCredits, lessThanOrEqualTo(4));
  });
}
