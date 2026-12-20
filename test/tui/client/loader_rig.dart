/// A fake engine around [ResultLoader] for the card output tests: it
/// serves `result` reads from fixed content, holds them until a test
/// releases them, and checks the loader's bounds after every step.
library;

import 'dart:math' as math;

import 'package:kehai/src/tui/model/result_loader.dart';
import 'package:test/test.dart';

import 'client_support.dart';

/// One `result` read the loader sent.
final class Sent {
  Sent(this.id, this.handle, this.from, this.lines, this.at);

  final String id;
  final String handle;
  final int from;
  final int lines;

  /// When it was sent, on the rig's clock.
  final Duration at;

  @override
  String toString() =>
      '$id $handle from:$from lines:$lines @${at.inMilliseconds}';
}

/// The rig. Content is set per handle in [content].
final class Rig {
  Rig() {
    loader = ResultLoader(clock: clock.call);
  }

  final TestClock clock = TestClock();
  late final ResultLoader loader;

  /// The lines of each result handle.
  final Map<String, List<String>> content = {};

  /// Every read sent, in order.
  final List<Sent> sent = [];

  /// Reads sent and not yet answered by the fake engine.
  final Map<String, Sent> outstanding = {};

  /// The lines each handle's replies returned, in order.
  final Map<String, List<int>> returned = {};

  /// The most reads in flight plus staged replies seen.
  int peakCredits = 0;

  /// The most cache charge seen.
  int peakCharge = 0;

  int _width = 100;

  /// Shows [visible] (and [nearby]) at [width] columns.
  void view(
    List<ViewUnit> visible, {
    int? width,
    List<UnitKey> nearby = const [],
  }) {
    _width = width ?? _width;
    loader.setView(LoaderView(width: _width, visible: visible, nearby: nearby));
    pump();
  }

  /// Collects the loader's commands and checks its bounds.
  void pump() {
    for (final command in loader.takeCommands()) {
      final read = Sent(
        command['id']! as String,
        command['handle']! as String,
        command['from']! as int,
        command['lines']! as int,
        clock.now,
      );
      sent.add(read);
      outstanding[read.id] = read;
    }
    check();
  }

  /// Checks the credit and charge bounds and that no two outstanding reads
  /// of one generation and handle overlap.
  void check() {
    final credits = loader.inFlight + loader.staged;
    peakCredits = math.max(peakCredits, credits);
    peakCharge = math.max(peakCharge, loader.charge);
    expect(credits, lessThanOrEqualTo(readCredits), reason: 'credits');
    expect(loader.charge, lessThanOrEqualTo(cacheCap), reason: 'charge');
    final list = outstanding.values.toList();
    for (var i = 0; i < list.length; i++) {
      for (var j = i + 1; j < list.length; j++) {
        final a = list[i];
        final b = list[j];
        if (a.handle != b.handle || _gen(a) != _gen(b)) continue;
        final (aStart, aEnd) = span(a);
        final (bStart, bEnd) = span(b);
        expect(
          aStart > bEnd || bStart > aEnd,
          isTrue,
          reason: 'overlapping reads $a and $b',
        );
      }
    }
  }

  String _gen(Sent read) => read.id.split('-')[1];

  /// The lines [read] asks for, resolved against its content.
  (int, int) span(Sent read) {
    final total = content[read.handle]!.length;
    final start = read.from < 0
        ? math.max(1, total + read.from + 1)
        : read.from;
    return (start, math.min(total, start + read.lines - 1));
  }

  /// The reads sent for [handle].
  List<Sent> readsOf(String handle) => [
    for (final r in sent)
      if (r.handle == handle) r,
  ];

  /// The last read sent for [handle].
  Sent last(String handle) => readsOf(handle).last;

  /// Answers [read] from content as the engine pages it: the JSON
  /// `lines` array stays within 64 KiB, a first line too long on its own
  /// is cut with `cut: true`, and [max] stops the reply sooner.
  void reply(Sent read, {int? max}) {
    expect(outstanding.remove(read.id), isNotNull, reason: '$read answered');
    final lines = content[read.handle]!;
    final total = lines.length;
    final (start, end) = span(read);
    final stop = max == null ? end : math.min(end, start + max - 1);
    final page = <String>[];
    var cut = false;
    var used = 2;
    for (var n = start; n <= stop && n <= total; n++) {
      final line = lines[n - 1];
      final room = _wireCap - used - (page.isEmpty ? 0 : 1);
      final cost = 2 + _encoded(line);
      if (cost <= room) {
        used += cost + (page.isEmpty ? 0 : 1);
        page.add(line);
        continue;
      }
      if (page.isEmpty) {
        page.add(_cutTo(line, room - 2));
        cut = true;
      }
      break;
    }
    returned.putIfAbsent(read.handle, () => []).addAll([
      for (var i = 0; i < page.length; i++) start + i,
    ]);
    loader.onReply(read.id, {
      'from': start,
      'last': start + page.length - 1,
      'total': total,
      'cut': cut,
      'lines': page,
    });
    pump();
  }

  /// Refuses [read] with `busy`.
  void busy(Sent read) => error(read, 'busy: too many result reads');

  /// Answers [read] with `error` [reason].
  void error(Sent read, String reason) {
    expect(outstanding.remove(read.id), isNotNull, reason: '$read answered');
    loader.onError(read.id, reason);
    pump();
  }

  /// Moves the clock to [time] and wakes the loader.
  void at(Duration time) {
    clock.now = time;
    loader.wake();
    pump();
  }

  /// Answers every outstanding read, oldest first, until none is left;
  /// [max] caps lines per reply.
  void drain({int? max, int limit = 10000, Set<Sent> hold = const {}}) {
    var steps = 0;
    while (true) {
      final next = [
        for (final r in outstanding.values)
          if (!hold.contains(r)) r,
      ];
      if (next.isEmpty) return;
      reply(next.first, max: max);
      if (++steps > limit) throw StateError('rig: no end');
    }
  }

  /// The held line numbers of [key].
  List<int> held(UnitKey key) =>
      loader.shown(key)?.lines.keys.toList() ?? const [];

  /// No line of [handle] was returned twice.
  void expectNoRangeReadTwice(String handle) {
    final seen = <int>{};
    for (final line in returned[handle] ?? const <int>[]) {
      expect(seen.add(line), isTrue, reason: 'line $line read twice');
    }
  }

  /// Replies one line at a time, oldest read first and leaving [hold]
  /// unanswered, until an outstanding read of [handle] starts at [from],
  /// and returns it.
  Sent until(
    String handle,
    int from, {
    int max = 1,
    Set<Sent> hold = const {},
  }) {
    for (var steps = 0; steps < 100000; steps++) {
      final match = [
        for (final r in outstanding.values)
          if (r.handle == handle && span(r).$1 == from) r,
      ];
      if (match.isNotEmpty) return match.single;
      final next = [
        for (final r in outstanding.values)
          if (!hold.contains(r)) r,
      ];
      if (next.isEmpty) throw StateError('no read of $handle from $from');
      reply(next.first, max: max);
    }
    throw StateError('no read of $handle from $from');
  }
}

/// A line of [n] ASCII `a` characters.
String ascii(int n) => 'a' * n;

/// A line of [n] DEL characters.
String del(int n) => '\x7f' * n;

/// A line charged exactly [charge] at [width] columns.
///
/// [n] characters fix the rows; two-byte `é` characters among them then
/// add bytes without adding columns.
String lineCharged(int charge, {int width = 100}) {
  int ascii(int n) =>
      n + lineCharge + rowCharge * math.max(1, (n + width - 1) ~/ width);
  // The longest all-ASCII line charged at most [charge].
  var n = math.max(0, charge - lineCharge - rowCharge);
  while (n > 0 && ascii(n) > charge) {
    n--;
  }
  final extra = charge - ascii(n);
  if (extra > n) throw ArgumentError('no line charged $charge');
  final line = 'é' * extra + 'a' * (n - extra);
  assert(chargeOf(line, width) == charge);
  return line;
}

/// The engine's cap on a reply's encoded `lines` array.
const int _wireCap = 64 * kib;

/// The JSON-encoded size of [line] without its quotes.
int _encoded(String line) {
  var size = 0;
  for (final rune in line.runes) {
    size += _runeSize(rune);
  }
  return size;
}

int _runeSize(int rune) {
  if (rune == 0x22 || rune == 0x5c) return 2;
  if (rune < 0x20) {
    return const {0x08, 0x09, 0x0a, 0x0c, 0x0d}.contains(rune) ? 2 : 6;
  }
  if (rune < 0x80) return 1;
  if (rune < 0x800) return 2;
  if (rune < 0x10000) return 3;
  return 4;
}

/// [line] cut after the last whole character within [room] encoded bytes.
String _cutTo(String line, int room) {
  final out = StringBuffer();
  var used = 0;
  for (final rune in line.runes) {
    final size = _runeSize(rune);
    if (used + size > room) break;
    used += size;
    out.writeCharCode(rune);
  }
  return out.toString();
}

/// One KiB.
const int kib = 1024;
