/// terminal-client → Admission after a start move.
library;

import 'package:kehai/src/tui/model/result_loader.dart';
import 'package:test/test.dart';

import 'loader_rig.dart';

const _a = 'r/0000000000a1';
const _b = 'r/0000000000b1';
const _pageA = UnitKey.page(_a, 1);
const _pageB = UnitKey.page(_b, 1);
const _tailB = UnitKey.tail(_b);

List<int> _lines(int from, int to) => [for (var l = from; l <= to; l++) l];

/// A's page: lines 1 to 31 of 60,000 DEL characters, 32 to 40 of one
/// ASCII character; line 35 is its top visible row.
List<String> _pageAContent() => [
  ...List.filled(31, del(60000)),
  ...List.filled(9, 'a'),
];

const _viewA = ViewUnit(_pageA, firstVisible: 35);

/// The orphan fixture: B is an unfolded page of 6,000 DEL characters a
/// line; A's first read is refused with `busy` at [start], B commits lines
/// 1 to 10 and its continuation from line 11 is returned held.
(Rig, Sent) _orphanFixture({Duration start = Duration.zero}) {
  final rig = Rig()
    ..content[_a] = _pageAContent()
    ..content[_b] = List.filled(40, del(6000));
  expect(chargeOf(del(6000), 100), 13744);
  rig.at(start);
  rig.view(const [_viewA, ViewUnit(_pageB)]);
  rig.busy(rig.last(_a));
  rig.reply(rig.last(_b));
  expect(rig.held(_pageB), _lines(1, 10));
  final continuation = rig.last(_b);
  expect(rig.span(continuation).$1, 11);
  return (rig, continuation);
}

/// Answers A's retry one line a reply until its read from line 31 is
/// outstanding, leaving [hold] unanswered; B is then trimmed to 1 to 6.
Sent _retryToLine31(Rig rig, {Set<Sent> hold = const {}}) {
  final from31 = rig.until(_a, 31, hold: hold);
  expect(rig.held(_pageA), _lines(1, 30));
  expect(rig.held(_pageB), _lines(1, 6), reason: 'B trimmed from its end');
  return from31;
}

void main() {
  test('Busy retry, trim, then a start move', () {
    final rig = Rig()
      ..content[_a] = _pageAContent()
      ..content[_b] = [del(60000)];
    rig.view(const [_viewA, ViewUnit(_tailB)]);
    rig.busy(rig.last(_a));
    rig.reply(rig.last(_b));
    expect(rig.held(_tailB), [1]);
    rig.at(const Duration(seconds: 1));
    final from31 = rig.until(_a, 31);
    expect(rig.held(_tailB), isEmpty, reason: 'B trimmed whole');
    rig.reply(from31);
    expect(rig.held(_pageA), _lines(35, 40));
    rig.drain();
    expect(rig.held(_pageA), _lines(35, 40));
    expect(rig.held(_tailB), [1]);
    expect(rig.readsOf(_b), hasLength(2), reason: 'B read once more');
    expect(rig.loader.inFlight + rig.loader.staged, 0);
    expect(rig.peakCredits, lessThanOrEqualTo(4));
    expect(rig.peakCharge, lessThanOrEqualTo(cacheCap));

    // The same lines as on the path with no refusal.
    final plain = Rig()
      ..content[_a] = _pageAContent()
      ..content[_b] = [del(60000)];
    plain.view(const [_viewA, ViewUnit(_tailB)]);
    plain.drain();
    expect(plain.held(_pageA), rig.held(_pageA));
    expect(plain.held(_tailB), rig.held(_tailB));
  });

  test('Orphan discarded before the start move', () {
    final (rig, continuation) = _orphanFixture();
    rig.at(const Duration(seconds: 1));
    final from31 = _retryToLine31(rig, hold: {continuation});
    final readsOfB = rig.readsOf(_b).length;
    rig.reply(continuation);
    expect(rig.held(_pageB), _lines(1, 6), reason: 'continuation discarded');
    expect(rig.readsOf(_b), hasLength(readsOfB), reason: 'no read of B');
    rig.reply(from31);
    expect(rig.held(_pageA), _lines(35, 40));
    expect(rig.span(rig.last(_b)).$1, 7);
    rig.drain();
    expect(rig.held(_pageB), _lines(1, 40));
    expect(rig.loader.inFlight + rig.loader.staged, 0);
    expect(rig.peakCredits, lessThanOrEqualTo(4));
    expect(rig.peakCharge, lessThanOrEqualTo(cacheCap));
  });

  test('Orphan still in flight across the start move', () {
    final (rig, continuation) = _orphanFixture();
    rig.at(const Duration(seconds: 1));
    final from31 = _retryToLine31(rig, hold: {continuation});
    rig.reply(from31);
    expect(rig.held(_pageA), _lines(35, 40));
    final recovery = rig.last(_b);
    expect(rig.span(recovery), (7, 10));
    rig.reply(continuation);
    expect(rig.held(_pageB), isNot(contains(11)), reason: 'discarded');
    rig.drain();
    expect(rig.held(_pageB), _lines(1, 40));
    expect(rig.readsOf(_b).where((r) => rig.span(r).$1 == 11), hasLength(2));
    expect(rig.loader.inFlight + rig.loader.staged, 0);
    expect(rig.peakCredits, lessThanOrEqualTo(4));
    expect(rig.peakCharge, lessThanOrEqualTo(cacheCap));
  });

  /// B's continuation refused at 10 s (time 0 of the scenario), A retried
  /// at once, and A's reply from line 31 released at [moveAt].
  Rig cancelledRetry(Duration moveAt) {
    final (rig, continuation) = _orphanFixture(
      start: const Duration(seconds: 9),
    );
    rig.at(const Duration(seconds: 10));
    rig.busy(continuation);
    final from31 = _retryToLine31(rig);
    expect(rig.last(_b), same(continuation), reason: 'B retry cancelled');
    rig.at(moveAt);
    rig.reply(from31);
    expect(rig.held(_pageA), _lines(35, 40));
    return rig;
  }

  test('Cancelled busy retry, then a start move', () {
    final early = cancelledRetry(const Duration(milliseconds: 10500));
    final recovery = early.last(_b);
    expect(early.span(recovery), (7, 10));
    expect(recovery.at, const Duration(milliseconds: 10500));
    early.reply(recovery);
    expect(early.held(_pageB), _lines(1, 10));
    expect(early.last(_b), same(recovery), reason: 'backoff until 11 s');
    early.at(const Duration(seconds: 11));
    expect(early.span(early.last(_b)).$1, 11);
    expect(early.last(_b).at, const Duration(seconds: 11));
    early.drain();
    expect(early.held(_pageB), _lines(1, 40));
    expect(early.loader.inFlight + early.loader.staged, 0);

    final late = cancelledRetry(const Duration(seconds: 12));
    final from7 = late.last(_b);
    expect(late.span(from7).$1, 7);
    expect(late.span(from7).$2, greaterThan(10));
    expect(from7.at, const Duration(seconds: 12));
    late.drain();
    expect(late.held(_pageB), _lines(1, 40));
    expect(late.loader.inFlight + late.loader.staged, 0);
    expect(late.peakCredits, lessThanOrEqualTo(4));
    expect(late.peakCharge, lessThanOrEqualTo(cacheCap));
  });

  test('Recovery reply arrives after the busy deadline', () {
    final rig = cancelledRetry(const Duration(milliseconds: 10500));
    final recovery = rig.last(_b);
    expect(rig.span(recovery), (7, 10));
    rig.at(const Duration(seconds: 11));
    expect(rig.last(_b), same(recovery), reason: 'no read from 11 yet');
    rig.at(const Duration(milliseconds: 11500));
    rig.reply(recovery);
    expect(rig.span(rig.last(_b)).$1, 11);
    rig.drain();
    expect(rig.held(_pageB), _lines(1, 40));
    expect(rig.loader.inFlight + rig.loader.staged, 0);
    expect(rig.peakCredits, lessThanOrEqualTo(4));
    expect(rig.peakCharge, lessThanOrEqualTo(cacheCap));
  });
}
