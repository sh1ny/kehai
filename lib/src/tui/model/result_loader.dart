/// The card output loader (design D6, D13): `result` reads under four read
/// credits and a 4 MiB charged cache, committed in viewport order.
///
/// It is a pure state machine. The model gives it the view ([setView]),
/// engine replies ([onReply], [onError]) and clock wake-ups ([wake]); it
/// answers with the `result` commands to send ([takeCommands]). Nothing in
/// it reads a clock but the injected one, so every timing rule runs on a
/// fake clock in tests.
library;

import 'dart:collection';
import 'dart:convert';
import 'dart:math' as math;

import '../safe_text.dart';

/// Reads in flight plus staged replies, at most.
const int readCredits = 4;

/// The most cache charge held, in bytes.
const int cacheCap = 4 * 1024 * 1024;

/// The charge of a unit, counted with its first line.
const int unitCharge = 256;

/// The charge of a line on top of its bytes.
const int lineCharge = 64;

/// The charge of one wrapped row of a line.
const int rowCharge = 16;

/// Lines in an unfolded card's page.
const int pageLines = 40;

/// Lines in a folded card's tail.
const int tailLines = 4;

/// How long a `busy` refusal holds its lines back.
const Duration busyBackoff = Duration(seconds: 1);

/// Shown where a unit's lines stop because the cache is full.
const String notLoadedText = 'output not loaded; scroll or resize to load';

/// Shown above a unit whose admission start moved.
const String earlierNotLoadedText =
    'earlier lines not loaded; scroll up to load';

/// Shown under a line returned with `cut: true`.
const String lineCutText = 'line cut at 64 KiB';

/// The charge of [text] as one output line at [width] columns: its UTF-8
/// bytes, [lineCharge], and [rowCharge] per row of its safe form.
int chargeOf(String text, int width) {
  var columns = 0;
  for (final line in safeLines(text, SafeKind.singleLine)) {
    columns += runColumns(line);
  }
  final rows = math.max(1, (columns + width - 1) ~/ width);
  return utf8.encode(text).length + lineCharge + rowCharge * rows;
}

/// A loadable range of one result: a folded card's tail ([page] 0) or an
/// unfolded card's page [page] (1-based, [pageLines] lines each).
final class UnitKey {
  /// The tail of [handle].
  const UnitKey.tail(this.handle) : page = 0;

  /// Page [page] of [handle].
  const UnitKey.page(this.handle, this.page) : assert(page > 0);

  /// The result handle.
  final String handle;

  /// 0 for the tail, else the page number.
  final int page;

  /// Whether this is a folded tail.
  bool get isTail => page == 0;

  @override
  bool operator ==(Object other) =>
      other is UnitKey && other.handle == handle && other.page == page;

  @override
  int get hashCode => Object.hash(handle, page);

  @override
  String toString() => isTail ? '$handle:tail' : '$handle:p$page';
}

/// A unit in the view, with the first of its lines on screen.
final class ViewUnit {
  /// Creates a view entry; [firstVisible] null means the unit's first line.
  const ViewUnit(this.key, {this.firstVisible});

  /// The unit.
  final UnitKey key;

  /// The first line of the unit on screen, or null for its first line.
  final int? firstVisible;

  @override
  bool operator ==(Object other) =>
      other is ViewUnit &&
      other.key == key &&
      other.firstVisible == firstVisible;

  @override
  int get hashCode => Object.hash(key, firstVisible);
}

/// What is on screen: [visible] units in viewport order and the [nearby]
/// units of one window above and below, at [width] columns.
final class LoaderView {
  /// Creates a view.
  const LoaderView({
    required this.width,
    this.visible = const [],
    this.nearby = const [],
  });

  /// The width output wraps at.
  final int width;

  /// The units on screen, in viewport order.
  final List<ViewUnit> visible;

  /// The units of one window above and below the screen.
  final List<UnitKey> nearby;

  @override
  bool operator ==(Object other) =>
      other is LoaderView &&
      other.width == width &&
      _sameList(other.visible, visible) &&
      _sameList(other.nearby, nearby);

  @override
  int get hashCode =>
      Object.hash(width, Object.hashAll(visible), Object.hashAll(nearby));
}

bool _sameList<T>(List<T> a, List<T> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// A held output line.
final class HeldLine {
  HeldLine._(this.text, this.cut, this.charge);

  /// The line as the engine returned it.
  final String text;

  /// Whether the engine cut it at 64 KiB.
  final bool cut;

  /// Its charge at the current width.
  int charge;
}

/// What a unit shows: its held lines and the notes around them.
final class UnitShown {
  const UnitShown._({
    required this.lines,
    required this.start,
    required this.total,
    required this.earlierNotLoaded,
    required this.notLoaded,
    required this.failure,
  });

  /// The held lines by line number, from the admission start.
  final Map<int, HeldLine> lines;

  /// The admission start, or null while a tail's start is unknown.
  final int? start;

  /// The result's line count, once a reply gave it.
  final int? total;

  /// Whether [earlierNotLoadedText] shows above the lines.
  final bool earlierNotLoaded;

  /// Whether [notLoadedText] shows after the lines.
  final bool notLoaded;

  /// The reason shown as `output unavailable: <reason>`, or null.
  final String? failure;
}

/// One `result` read.
final class _Read {
  _Read({
    required this.id,
    required this.generation,
    required this.owner,
    required this.from,
    required this.count,
    required this.epoch,
    required this.first,
    required this.start,
    required this.end,
  });

  final String id;
  final int generation;
  final UnitKey owner;

  /// As sent: negative for a tail counted from the end.
  final int from;
  final int count;
  final int epoch;

  /// Whether it is the unit's first read (nothing of the unit had arrived).
  final bool first;

  /// The lines it asks for; null while a tail's total is unknown.
  final int? start;
  final int? end;

  /// Set when a trim removed its predecessor in the same view.
  bool orphaned = false;
}

/// A reply kept until the units before it commit, holding its credit.
final class _Staged {
  _Staged(this.from, this.lines, this.cut);

  final int from;
  final List<String> lines;

  /// Whether the last line was cut.
  final bool cut;

  int get last => from + lines.length - 1;
}

/// Lines of one handle refused with `busy`, held back until [deadline].
final class _Refusal {
  _Refusal(this.start, this.end, this.deadline);

  /// The refused lines; a null [start] is the tail of an unknown total.
  final int? start;
  final int? end;
  final Duration deadline;
}

final class _Unit {
  _Unit(this.key);

  final UnitKey key;
  final SplayTreeMap<int, HeldLine> held = SplayTreeMap();
  final List<_Staged> staged = [];

  /// The admission start; null for a tail whose total is unknown.
  int? start;
  bool moved = false;
  int epoch = 0;

  /// Lines from here on are not loaded in this view (0: none of the unit).
  int? stopAt;

  /// The failure shown, `busy` included.
  String? failure;

  /// Whether the failure was a `busy` refusal of the first read.
  bool busyFirst = false;

  /// Whether the unit no longer holds back later units in this view.
  bool released = false;

  int charge = 0;
  int lastUse = 0;
}

/// Where the next read of a unit starts, or why none is sent.
sealed class _Need {
  const _Need();
}

final class _Nothing extends _Need {
  const _Nothing();
}

final class _Wait extends _Need {
  const _Wait();
}

final class _Send extends _Need {
  const _Send(this.from, this.count, this.start, this.end);

  final int from;
  final int count;
  final int? start;
  final int? end;
}

/// The loader. See the library comment.
final class ResultLoader {
  /// Creates a loader reading time from [clock].
  ResultLoader({required this.clock, this._newId});

  /// Gives each read a fresh id; without one, ids are `rr-<generation>-<n>`.
  final String Function()? _newId;

  /// The injected clock.
  final Duration Function() clock;

  int _generation = 0;
  int _sequence = 0;
  int _use = 0;
  LoaderView _view = const LoaderView(width: 80);

  final Map<UnitKey, _Unit> _units = {};
  final Map<String, int> _totals = {};
  final Map<String, List<_Refusal>> _refusals = {};
  final Map<String, _Read> _inFlight = {};
  final Map<UnitKey, int> _visibleIndex = {};
  final Map<UnitKey, int?> _firstVisible = {};
  final List<Map<String, Object?>> _commands = [];

  /// The mirror generation reads carry; a resync raises it.
  int get generation => _generation;

  /// Reads sent and not yet answered.
  int get inFlight => _inFlight.length;

  /// Replies kept until the units before them commit.
  int get staged => _units.values.fold(0, (n, u) => n + u.staged.length);

  /// The cache charge held.
  int get charge => _charge;
  int _charge = 0;

  /// The current view.
  LoaderView get view => _view;

  /// The `result` commands to send, in order; taking them clears them.
  List<Map<String, Object?>> takeCommands() {
    final out = List.of(_commands);
    _commands.clear();
    return out;
  }

  /// Whether [id] names a read of this loader still in flight.
  bool owns(String id) => _inFlight.containsKey(id);

  /// The earliest busy deadline still ahead, for the model's timer.
  Duration? get nextDeadline {
    final now = clock();
    Duration? best;
    for (final list in _refusals.values) {
      for (final r in list) {
        if (r.deadline > now && (best == null || r.deadline < best)) {
          best = r.deadline;
        }
      }
    }
    return best;
  }

  /// The result's line count, once a reply in this generation gave it.
  int? totalOf(String handle) => _totals[handle];

  /// What [key] shows, or null when nothing is known of it.
  UnitShown? shown(UnitKey key) {
    final unit = _units[key];
    if (unit == null) return null;
    final total = _totals[key.handle];
    final natural = _naturalStart(key);
    final next = _nextLine(unit);
    final stopped =
        unit.stopAt != null &&
        (next == null || next >= unit.stopAt!) &&
        !_complete(unit);
    return UnitShown._(
      lines: Map.unmodifiable(unit.held),
      start: unit.start,
      total: total,
      earlierNotLoaded:
          unit.start != null && natural != null && unit.start! > natural,
      notLoaded:
          unit.failure == null &&
          (stopped || (unit.released && !_complete(unit))),
      failure: unit.failure,
    );
  }

  /// Starts a new generation after a resync: the cache is dropped, and
  /// replies to older reads are dropped when they arrive.
  void resync() {
    _generation++;
    _units.clear();
    _charge = 0;
    _totals.clear();
    _refusals.clear();
  }

  /// Sets the view; an equal view changes nothing.
  void setView(LoaderView view) {
    if (view == _view) return;
    final widthChanged = view.width != _view.width;
    _view = view;
    _visibleIndex.clear();
    _firstVisible.clear();
    for (var i = 0; i < view.visible.length; i++) {
      final entry = view.visible[i];
      if (_visibleIndex.containsKey(entry.key)) continue;
      _visibleIndex[entry.key] = i;
      _firstVisible[entry.key] = entry.firstVisible;
    }
    _use++;
    for (final key in [...view.visible.map((v) => v.key), ...view.nearby]) {
      final unit = _units.putIfAbsent(key, () => _Unit(key));
      unit.lastUse = _use;
    }
    if (widthChanged) {
      for (final unit in _units.values) {
        var charge = unit.held.isEmpty ? 0 : unitCharge;
        for (final line in unit.held.values) {
          line.charge = chargeOf(line.text, view.width);
          charge += line.charge;
        }
        _charge += charge - unit.charge;
        unit.charge = charge;
      }
    }
    // A view change drops staged replies (their credits return), resets
    // every admission start and ends the trims and stops of the old view.
    for (final unit in _units.values) {
      unit.staged.clear();
      unit.stopAt = null;
      unit.moved = false;
      if (!unit.busyFirst) unit.released = false;
      final natural = _naturalStart(unit.key);
      if (unit.start != null && unit.start != natural) unit.epoch++;
      unit.start = natural;
      // Lines before the start were released when it moved.
      if (natural != null) {
        for (final line in unit.held.keys.where((l) => l < natural).toList()) {
          _release(unit, line);
        }
      }
    }
    _admitHeld();
    _settle();
  }

  /// Clock moved: busy deadlines may have passed.
  void wake() => _dispatch();

  /// A reply to read [id]: `{from, last, total, cut, lines}`.
  void onReply(String id, Map<String, Object?> reply) {
    final read = _inFlight.remove(id);
    if (read == null) return;
    final from = reply['from'];
    final total = reply['total'];
    final rawLines = reply['lines'];
    if (read.generation != _generation ||
        from is! int ||
        total is! int ||
        rawLines is! List<Object?>) {
      _settle();
      return;
    }
    _totals[read.owner.handle] = total;
    final unit = _accepting(read);
    if (unit == null) {
      _settle();
      return;
    }
    unit.start ??= _naturalStart(unit.key);
    final lines = [for (final line in rawLines) '$line'];
    if (unit.busyFirst) {
      unit
        ..busyFirst = false
        ..failure = null;
    }
    final entry = _Staged(from, lines, reply['cut'] == true);
    final index = _visibleIndex[unit.key];
    if (index == null) {
      _commitNearby(unit, entry);
      _settle();
      return;
    }
    if (_headWithoutCredit(index)) {
      // The head holds no credit: this reply gives its credit up to the
      // head and is read again later.
      _settle();
      return;
    }
    unit.staged.add(entry);
    _settle();
  }

  /// An `error` addressed to read [id].
  void onError(String id, String message) {
    final read = _inFlight.remove(id);
    if (read == null) return;
    if (read.generation != _generation) {
      _settle();
      return;
    }
    final busy = message.startsWith('busy');
    if (busy) {
      // The deadline belongs to the refused lines, whatever made the read
      // obsolete.
      _refusals
          .putIfAbsent(read.owner.handle, () => [])
          .add(_Refusal(read.start, read.end, clock() + busyBackoff));
    }
    final unit = _accepting(read);
    if (unit != null) {
      final nothingYet = unit.held.isEmpty && unit.staged.isEmpty;
      if (busy) {
        unit.released = true;
        if (nothingYet) {
          unit
            ..failure = message
            ..busyFirst = true;
        }
      } else {
        unit
          ..failure = message
          ..busyFirst = false;
        if (unit.staged.isEmpty) unit.released = true;
      }
    }
    _settle();
  }

  // Internals.

  /// The unit [read] still serves, or null when its reply is dropped.
  _Unit? _accepting(_Read read) {
    final unit = _units[read.owner];
    if (unit == null || read.orphaned || read.epoch != unit.epoch) return null;
    if (!_visibleIndex.containsKey(unit.key) &&
        !_view.nearby.contains(unit.key)) {
      return null;
    }
    final start = unit.start ?? _naturalStart(unit.key);
    if (start == null) return unit;
    final from = read.from < 0 ? start : read.from;
    if (unit.stopAt != null && from >= unit.stopAt!) return null;
    if (from == start || _present(unit, from - 1)) return unit;
    return null;
  }

  /// The first line of [key] with nothing earlier in its range.
  int? _naturalStart(UnitKey key) {
    if (!key.isTail) return (key.page - 1) * pageLines + 1;
    final total = _totals[key.handle];
    if (total == null) return null;
    return math.max(1, total - tailLines + 1);
  }

  /// The last line of [key]'s range, as far as it is known.
  int _end(UnitKey key) {
    final total = _totals[key.handle];
    if (key.isTail) return total ?? 0;
    final end = key.page * pageLines;
    return total == null ? end : math.min(end, total);
  }

  bool _present(_Unit unit, int line) =>
      unit.held.containsKey(line) ||
      unit.staged.any((s) => line >= s.from && line <= s.last);

  /// The first line the unit lacks from its start: 0 for a tail whose
  /// total is unknown, null when it lacks nothing it may load.
  int? _nextLine(_Unit unit) {
    final start = unit.start ?? _naturalStart(unit.key);
    if (start == null) {
      if (unit.stopAt == 0) return null;
      return 0;
    }
    final end = _end(unit.key);
    var line = start;
    while (line <= end && _present(unit, line)) {
      line++;
    }
    if (line > end) return null;
    if (unit.stopAt != null && line >= unit.stopAt!) return null;
    return line;
  }

  bool _complete(_Unit unit) {
    final start = unit.start;
    if (start == null || !_totals.containsKey(unit.key.handle)) return false;
    final end = _end(unit.key);
    for (var line = start; line <= end; line++) {
      if (!unit.held.containsKey(line)) return false;
    }
    return true;
  }

  /// Whether [unit] lets later units commit.
  bool _settled(_Unit unit) {
    if (unit.staged.isNotEmpty) return false;
    if (unit.released || unit.failure != null) return true;
    return _nextLine(unit) == null;
  }

  /// Whether a unit before viewport position [index] has not settled.
  bool _heldBack(int index) {
    for (final entry in _visibleIndex.entries) {
      if (entry.value >= index) continue;
      if (!_settled(_units[entry.key]!)) return true;
    }
    return false;
  }

  /// Whether the head, the earliest unsettled unit before position
  /// [index], holds no credit: no read of its own in flight and no
  /// staged reply.
  bool _headWithoutCredit(int index) {
    for (final unit in _ordered()) {
      if (_visibleIndex[unit.key]! >= index) return false;
      if (_settled(unit)) continue;
      if (unit.staged.isNotEmpty) return false;
      for (final read in _inFlight.values) {
        if (read.generation == _generation && read.owner == unit.key) {
          return false;
        }
      }
      return true;
    }
    return false;
  }

  /// The visible units in viewport order.
  List<_Unit> _ordered() {
    final keys = _visibleIndex.keys.toList()
      ..sort((a, b) => _visibleIndex[a]!.compareTo(_visibleIndex[b]!));
    return [for (final key in keys) _units[key]!];
  }

  /// The next read [unit] needs.
  _Need _need(_Unit unit) {
    if (unit.failure != null && !unit.busyFirst) return const _Nothing();
    final next = _nextLine(unit);
    if (next == null) return const _Nothing();
    final handle = unit.key.handle;
    final reads = [
      for (final r in _inFlight.values)
        if (r.generation == _generation && r.owner.handle == handle) r,
    ];
    final now = clock();
    final refusals = [
      for (final r in _refusals[handle] ?? const <_Refusal>[])
        if (r.deadline > now) r,
    ];
    final total = _totals[handle];
    if (next == 0) {
      // A tail whose total is unknown: the first read counts from the end.
      if (reads.isNotEmpty || refusals.isNotEmpty) return const _Wait();
      return const _Send(-tailLines, tailLines, null, null);
    }
    var end = _end(unit.key);
    if (total == null && unit.key.isTail) return const _Wait();
    if (unit.stopAt != null) end = math.min(end, unit.stopAt! - 1);
    for (final line in unit.held.keys) {
      if (line > next) {
        end = math.min(end, line - 1);
        break;
      }
    }
    for (final s in unit.staged) {
      if (s.from > next) end = math.min(end, s.from - 1);
    }
    var limited = false;
    for (final r in reads) {
      final (start, last) = _span(r, total);
      if (start <= next && next <= last) return const _Wait();
      if (start > next && start - 1 < end) {
        end = start - 1;
        limited = true;
      }
    }
    for (final r in refusals) {
      final (start, last) = _refusedSpan(r, total);
      if (start <= next && next <= last) return const _Wait();
      if (start > next && start - 1 < end) {
        end = start - 1;
        limited = true;
      }
    }
    if (end < next) return const _Nothing();
    final tailFirst =
        unit.key.isTail &&
        unit.held.isEmpty &&
        unit.staged.isEmpty &&
        next == unit.start &&
        !limited &&
        end == _end(unit.key);
    if (tailFirst) {
      return _Send(-tailLines, tailLines, next, end);
    }
    return _Send(next, end - next + 1, next, end);
  }

  (int, int) _span(_Read read, int? total) {
    final start = read.start;
    final end = read.end;
    if (start != null && end != null) return (start, end);
    if (total == null) return (1, 1 << 30);
    return (math.max(1, total - tailLines + 1), total);
  }

  (int, int) _refusedSpan(_Refusal refusal, int? total) {
    final start = refusal.start;
    final end = refusal.end;
    if (start != null && end != null) return (start, end);
    if (total == null) return (1, 1 << 30);
    return (math.max(1, total - tailLines + 1), total);
  }

  /// Commits what may commit, then sends reads for free credits.
  void _settle() {
    _drain();
    _dispatch();
  }

  void _dispatch() {
    var free = readCredits - inFlight - staged;
    if (free <= 0) return;
    for (final unit in [
      ..._ordered(),
      for (final key in _view.nearby)
        if (!_visibleIndex.containsKey(key)) ?_units[key],
    ]) {
      if (free <= 0) break;
      if (_inFlight.values.any(
        (r) =>
            r.owner == unit.key &&
            r.generation == _generation &&
            r.epoch == unit.epoch &&
            !r.orphaned &&
            _covers(r, _nextLine(unit)),
      )) {
        continue;
      }
      final need = _need(unit);
      if (need is! _Send) continue;
      final id = _newId?.call() ?? 'rr-$_generation-${++_sequence}';
      _inFlight[id] = _Read(
        id: id,
        generation: _generation,
        owner: unit.key,
        from: need.from,
        count: need.count,
        epoch: unit.epoch,
        first: unit.held.isEmpty && unit.staged.isEmpty,
        start: need.start,
        end: need.end,
      );
      _commands.add({
        'type': 'result',
        'id': id,
        'handle': unit.key.handle,
        'from': need.from,
        'lines': need.count,
      });
      free--;
    }
  }

  bool _covers(_Read read, int? line) {
    if (line == null) return false;
    final (start, end) = _span(read, _totals[read.owner.handle]);
    return start <= line && line <= end;
  }

  /// Commits staged replies of units whose predecessors have settled.
  void _drain() {
    var progress = true;
    while (progress) {
      progress = false;
      final ordered = _ordered();
      for (var i = 0; i < ordered.length; i++) {
        final unit = ordered[i];
        if (unit.staged.isNotEmpty && !_heldBack(i)) {
          unit.staged.sort((a, b) => a.from.compareTo(b.from));
          final entry = unit.staged.removeAt(0);
          _commit(unit, i, entry);
          if (unit.failure != null && unit.staged.isEmpty) {
            unit.released = true;
          }
          progress = true;
          break;
        }
      }
    }
  }

  /// Admits [entry]'s lines into [unit] at viewport position [index].
  void _commit(_Unit unit, int index, _Staged entry) {
    for (var i = 0; i < entry.lines.length; i++) {
      final line = entry.from + i;
      final start = unit.start!;
      if (line < start || unit.held.containsKey(line)) continue;
      if (line > _end(unit.key)) break;
      if (unit.stopAt != null && line >= unit.stopAt!) {
        // The stop drops the rest; its staged followers go with it.
        unit.staged.clear();
        break;
      }
      final cut = entry.cut && i == entry.lines.length - 1;
      final text = entry.lines[i];
      final lineCost = chargeOf(text, _view.width);
      final cost = lineCost + (unit.held.isEmpty ? unitCharge : 0);
      switch (_room(unit, index, line, cost)) {
        case _Room.fits:
          unit.held[line] = HeldLine._(text, cut, lineCost);
          _add(unit, cost);
        case _Room.moved:
          // The start moved past this line; later lines of the reply from
          // the new start are taken below.
          if (line >= unit.start!) {
            final again = chargeOf(text, _view.width);
            final cost2 = again + (unit.held.isEmpty ? unitCharge : 0);
            if (_room(unit, index, line, cost2) == _Room.fits) {
              unit.held[line] = HeldLine._(text, cut, again);
              _add(unit, cost2);
            } else {
              _stop(unit, index, line);
              return;
            }
          }
        case _Room.stop:
          _stop(unit, index, line);
          return;
      }
    }
  }

  /// Makes room for [cost] at [line] of [unit]: evicts units off screen,
  /// then trims later visible lines from the end; moves the unit's start
  /// when that is not enough and the line is at or before its first
  /// visible line.
  _Room _room(_Unit unit, int index, int line, int cost) {
    if (charge + cost <= cacheCap) return _Room.fits;
    _evictOffScreen(cost);
    if (charge + cost <= cacheCap) return _Room.fits;
    // Trim later lines only when that makes room: a line that does not
    // fit even then moves the start or stops, and the later lines stay.
    if (charge - _trimmable(index, line) + cost <= cacheCap) {
      _trimAfter(index, line, cost);
      return _Room.fits;
    }
    final first = _firstVisible[unit.key] ?? unit.start!;
    if (!unit.moved && line <= first && first > unit.start!) {
      _moveStart(unit, index, first);
      return _Room.moved;
    }
    return _Room.stop;
  }

  void _evictOffScreen(int cost) {
    final off = [
      for (final unit in _units.values)
        if (!_visibleIndex.containsKey(unit.key) && unit.charge > 0) unit,
    ]..sort((a, b) => a.lastUse.compareTo(b.lastUse));
    for (final unit in off) {
      if (charge + cost <= cacheCap) return;
      for (final line in unit.held.keys.toList()) {
        _release(unit, line);
      }
    }
  }

  /// The charge held after ([index], [line]) in viewport order.
  int _trimmable(int index, int line) {
    final ordered = _ordered();
    var total = 0;
    for (var i = index; i < ordered.length; i++) {
      final unit = ordered[i];
      if (i > index) {
        total += unit.charge;
        continue;
      }
      for (final entry in unit.held.entries) {
        if (entry.key > line) total += entry.value.charge;
      }
    }
    return total;
  }

  /// Trims held lines after ([index], [line]) in viewport order, last
  /// first, until [cost] fits.
  void _trimAfter(int index, int line, int cost) {
    final ordered = _ordered();
    for (var i = ordered.length - 1; i >= index; i--) {
      final unit = ordered[i];
      for (final held in unit.held.keys.toList().reversed) {
        if (charge + cost <= cacheCap) return;
        if (i == index && held <= line) break;
        _trim(unit, held);
      }
    }
  }

  /// Removes [line] of [unit] in this view: nothing from it on is read
  /// again until the view changes or a start moves.
  void _trim(_Unit unit, int line) {
    _release(unit, line);
    unit.stopAt = math.min(unit.stopAt ?? line, line);
    for (final read in _inFlight.values) {
      if (read.owner == unit.key && (read.start ?? 0) > line) {
        read.orphaned = true;
      }
    }
    unit.staged.removeWhere((s) => s.from >= line);
  }

  void _release(_Unit unit, int line) {
    final held = unit.held.remove(line);
    if (held == null) return;
    _add(unit, -held.charge);
    if (unit.held.isEmpty) _add(unit, -unitCharge);
  }

  void _add(_Unit unit, int delta) {
    unit.charge += delta;
    _charge += delta;
  }

  void _moveStart(_Unit unit, int index, int first) {
    unit
      ..start = first
      ..moved = true
      ..epoch += 1;
    for (final line in unit.held.keys.where((l) => l < first).toList()) {
      _release(unit, line);
    }
    unit.staged.removeWhere((s) => s.last < first);
    unit.stopAt = null;
    // Admission goes on over the later units, as from a cold cache.
    final ordered = _ordered();
    for (var i = index + 1; i < ordered.length; i++) {
      ordered[i].stopAt = null;
    }
  }

  /// [line] of [unit] does not fit: it and every later unit stop here.
  void _stop(_Unit unit, int index, int line) {
    unit.stopAt = math.min(unit.stopAt ?? line, line);
    unit.staged.clear();
    // Admission stopped first: the stop shows, not a later failure.
    if (!unit.busyFirst) unit.failure = null;
    final ordered = _ordered();
    for (var i = index + 1; i < ordered.length; i++) {
      final later = ordered[i];
      later.stopAt = 0;
      later.staged.clear();
    }
  }

  /// Admits a nearby unit's reply into free charge, evicting only units
  /// out of the read window.
  void _commitNearby(_Unit unit, _Staged entry) {
    for (var i = 0; i < entry.lines.length; i++) {
      final line = entry.from + i;
      final start = unit.start!;
      if (line < start || unit.held.containsKey(line)) continue;
      if (line > _end(unit.key)) break;
      final text = entry.lines[i];
      final lineCost = chargeOf(text, _view.width);
      final cost = lineCost + (unit.held.isEmpty ? unitCharge : 0);
      if (charge + cost > cacheCap) {
        final outside = [
          for (final u in _units.values)
            if (!_visibleIndex.containsKey(u.key) &&
                !_view.nearby.contains(u.key) &&
                u.charge > 0)
              u,
        ]..sort((a, b) => a.lastUse.compareTo(b.lastUse));
        for (final u in outside) {
          if (charge + cost <= cacheCap) break;
          for (final l in u.held.keys.toList()) {
            _release(u, l);
          }
        }
      }
      if (charge + cost > cacheCap) return;
      unit.held[line] = HeldLine._(
        text,
        entry.cut && i == entry.lines.length - 1,
        lineCost,
      );
      _add(unit, cost);
    }
  }

  /// Re-admits held lines after a view change, in viewport order: what no
  /// longer fits is trimmed from the end, and a unit whose fitting prefix
  /// stops at or before its first visible line moves its start there.
  void _admitHeld() {
    final ordered = _ordered();
    var used = 0;
    for (final unit in _units.values) {
      if (!_visibleIndex.containsKey(unit.key)) used += unit.charge;
    }
    var prefix = 0;
    for (var i = 0; i < ordered.length; i++) {
      final unit = ordered[i];
      final start = unit.start;
      if (start == null || unit.held.isEmpty) continue;
      var first = true;
      for (final line in unit.held.keys.toList()) {
        final cost = unit.held[line]!.charge + (first ? unitCharge : 0);
        first = false;
        if (prefix + cost <= cacheCap) {
          prefix += cost;
          continue;
        }
        // Over the cap even with every off-screen unit evicted.
        _evictOffScreen(cacheCap);
        _trimAfter(i, line - 1, 0);
        final fv = _firstVisible[unit.key] ?? start;
        if (!unit.moved && line <= fv && fv > start) {
          _moveStart(unit, i, fv);
        } else {
          _stop(unit, i, line);
        }
        return;
      }
    }
    if (used + prefix > cacheCap) _evictOffScreen(0);
  }
}

enum _Room { fits, moved, stop }
