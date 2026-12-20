/// Transcript search (design D5): a scan in slices of at most
/// [searchSliceBytes] of text and [searchBlockLimit] blocks a frame, over
/// the text the mirror holds; card output is not searched.
///
/// A match is held as its block and an offset in the block's searched
/// text. The retained matches are always the first [searchCap] in
/// transcript order. A scan that stopped at the cap keeps its frontier,
/// where it resumes when matches are dropped. A block that changes or goes
/// away drops its matches; one before the frontier is scanned again before
/// the scan goes past the frontier.
library;

import 'dart:math' as math;

import '../safe_text.dart' show utf8Bytes;
import 'transcript.dart';

/// The UTF-8 bytes of text one frame's scan reads.
const searchSliceBytes = 256 * 1024;

/// The blocks one frame's scan visits.
const searchBlockLimit = 4096;

/// The matches a search keeps.
const searchCap = 10000;

/// The longest query, in UTF-8 bytes.
const queryLimitBytes = 1024;

/// The notice for a query over [queryLimitBytes].
const queryTooLongText = 'search text too long (limit 1 KiB)';

/// What the bar always says.
const cardOutputNotSearchedText = 'card output is not searched';

/// The bar when the selected match went away and none follows it.
const matchGoneText = 'match gone';

/// The bar when a finished scan found nothing.
const noMatchesText = '0 matches';

/// The bar while the scan has found nothing yet.
const searchingText = 'searching…';

/// The text search covers in [block]: a prompt's, a steer's or a step's
/// text, and a card's title, target and status line.
String searchTextOf(Block block) {
  final card = block.card;
  if (card == null) return block.text;
  final head = [card.tool, if (card.argument.isNotEmpty) card.argument];
  final foot = [
    card.label,
    ?card.summary,
    if (card.status == 'failed') ?card.reason,
  ];
  return '${head.join(' ')}\n${foot.join(' · ')}';
}

/// One match: its block and the UTF-16 offset in the block's searched
/// text.
final class SearchMatch {
  const SearchMatch(this.block, this.offset);

  final String block;
  final int offset;

  @override
  bool operator ==(Object other) =>
      other is SearchMatch && other.block == block && other.offset == offset;

  @override
  int get hashCode => Object.hash(block, offset);

  @override
  String toString() => '$block@$offset';
}

/// The part of one block a frame scanned, in UTF-8 bytes of its searched
/// text.
final class SearchSlice {
  const SearchSlice(this.block, this.from, this.to);

  final String block;
  final int from;
  final int to;

  @override
  String toString() => '$block[$from, $to)';
}

/// A place in a block's searched text, as a UTF-16 and a UTF-8 offset.
final class _Place {
  _Place(this.key, this.text, this.unit, this.byte);

  final String key;
  final String text;
  int unit;
  int byte;

  bool get atEnd => unit >= text.length;
}

/// The search over the transcript's blocks.
final class TranscriptSearch {
  /// A search over the blocks [blocks] gives.
  TranscriptSearch(
    List<Block> Function() blocks, {
    this.sliceBytes = searchSliceBytes,
    this.blockLimit = searchBlockLimit,
  }) : _source = blocks;

  final List<Block> Function() _source;
  final int sliceBytes;
  final int blockLimit;

  String _query = '';
  int _queryBytes = 0;

  List<Block> _list = const [];
  Map<String, int> _index = const {};

  /// The searched text of each block wholly scanned before the frontier.
  final _scanned = <String, String>{};

  /// The matches by block, offsets ascending.
  final _matches = <String, List<int>>{};
  int _count = 0;

  /// Blocks before the frontier to scan again, and the one being scanned.
  final _queue = <String>{};
  _Place? _rescan;

  /// Where the forward scan resumes; null before the first block.
  _Place? _frontier;

  /// The frontier is just after the last retained match, worked out when
  /// it is next needed.
  bool _frontierAfterLast = false;

  /// Whether the scan stopped at [searchCap].
  bool _capped = false;

  SearchMatch? _selected;

  /// Where a dropped selection was: a block index and an offset.
  (int, int)? _dropped;
  bool _gone = false;
  SearchMatch? _reveal;

  int _lastHint = 0;

  /// What the last frame scanned.
  final slices = <SearchSlice>[];

  /// The blocks the last frame visited.
  int blocksVisited = 0;

  /// The bytes the last frame scanned.
  int bytesScanned = 0;

  String get query => _query;

  /// The retained matches.
  int get count => _count;

  /// Whether the scan stopped at the cap.
  bool get capped => _capped;

  SearchMatch? get selected => _selected;

  /// The matches in [block], offsets ascending.
  List<int> matchesIn(String block) => List.unmodifiable(_matches[block] ?? []);

  /// A match to scroll to, once.
  SearchMatch? takeReveal() {
    final reveal = _reveal;
    _reveal = null;
    return reveal;
  }

  /// Whether the scan has work left.
  bool get working {
    if (_query.isEmpty) return false;
    _sync();
    return _queue.isNotEmpty ||
        _rescan != null ||
        (!_capped && !_forwardDone());
  }

  /// Starts a new search for [query]; any scan in progress stops.
  void setQuery(String query) {
    _query = query;
    _queryBytes = _bytesOf(query);
    _clear();
    _selected = null;
    _dropped = null;
    _gone = false;
    _reveal = null;
  }

  /// The mirror was replaced: every match is dropped and found again.
  void resync() {
    if (_selected case final s?) {
      _dropped = (_index[s.block] ?? 0, s.offset);
      _selected = null;
    }
    _clear();
  }

  void _clear() {
    _matches.clear();
    _count = 0;
    _scanned.clear();
    _queue.clear();
    _rescan = null;
    _frontier = null;
    _frontierAfterLast = false;
    _capped = false;
    _list = const [];
    _index = const {};
    _lastHint = 0;
  }

  /// The bar's status: the selected match and the count, or why there is
  /// none.
  String get status {
    if (_query.isEmpty) return '';
    if (_gone) return matchGoneText;
    final total = _capped ? '$searchCap+' : '$_count';
    final selected = _selected;
    if (selected != null) return '${_rankOf(selected)}/$total';
    if (_count == 0) return working ? searchingText : noMatchesText;
    return '$total matches';
  }

  /// Selects the next match after the selected one, round to the first.
  void next() => _move(forward: true);

  /// Selects the match before the selected one, round to the last.
  void previous() => _move(forward: false);

  /// One frame's scan.
  void step() {
    slices.clear();
    blocksVisited = 0;
    bytesScanned = 0;
    _sync();
    if (_query.isEmpty) return;
    var left = sliceBytes;
    while (left > 0 && blocksVisited < blockLimit) {
      final place = _target();
      if (place == null) break;
      blocksVisited++;
      final (used, stopped) = _scan(place, left);
      left -= used;
      if (stopped) break;
      if (!place.atEnd) break;
      _finish(place);
    }
    _settleSelection();
  }

  // Blocks.

  /// Takes in the blocks as they are now.
  void _sync() {
    final list = _source();
    if (identical(list, _list)) return;
    final old = _list;
    final oldIndex = _index;
    _list = list;
    _index = {for (var i = 0; i < list.length; i++) list[i].key: i};
    _lastHint = 0;
    for (final key in _matches.keys) {
      final i = _index[key];
      if (i != null && i > _lastHint) _lastHint = i;
    }

    // Removed blocks drop their matches.
    for (final key in {..._scanned.keys, ..._matches.keys}) {
      if (_index.containsKey(key)) continue;
      _drop(key, _nextSurviving(old, oldIndex[key]));
      _scanned.remove(key);
    }
    _queue.removeWhere((key) => !_index.containsKey(key));
    if (_rescan case final r? when !_index.containsKey(r.key)) _rescan = null;

    // The frontier's block removed or changed.
    final frontier = _frontierPlace();
    if (frontier != null) {
      final i = _index[frontier.key];
      if (i == null) {
        final next = _nextSurviving(old, oldIndex[frontier.key]);
        if (next < list.length) {
          final block = list[next];
          _frontier = _Place(block.key, searchTextOf(block), 0, 0);
        } else if (list.isEmpty) {
          _frontier = null;
        } else {
          final last = list.last;
          final text = searchTextOf(last);
          _frontier = _Place(last.key, text, text.length, _bytesOf(text));
        }
      } else {
        final text = searchTextOf(list[i]);
        if (text != frontier.text) {
          _drop(frontier.key, i);
          _scanned.remove(frontier.key);
          _frontier = _Place(frontier.key, text, 0, 0);
        }
      }
    }

    // Changed or new blocks before the frontier are scanned again.
    final front = _frontierPlace();
    final end = front == null ? 0 : _index[front.key] ?? 0;
    for (var i = 0; i < end; i++) {
      final block = list[i];
      final text = searchTextOf(block);
      final seen = _scanned[block.key];
      if (seen == text) continue;
      if (seen == null && _queue.contains(block.key)) {
        final r = _rescan;
        if (r != null && r.key == block.key && r.text != text) {
          _drop(block.key, i);
          _rescan = null;
        }
        continue;
      }
      _drop(block.key, i);
      _scanned.remove(block.key);
      _queue.add(block.key);
    }
  }

  /// The index in the current list of the first block after old index
  /// [oldIndex] that remains.
  int _nextSurviving(List<Block> old, int? oldIndex) {
    if (oldIndex == null) return _list.length;
    for (var j = oldIndex + 1; j < old.length; j++) {
      final i = _index[old[j].key];
      if (i != null) return i;
    }
    return _list.length;
  }

  // Scanning.

  /// Where the next slice starts: a rescan first, then the frontier.
  _Place? _target() {
    final rescan = _rescan;
    if (rescan != null) return rescan;
    if (_queue.isNotEmpty) {
      final key = _queue.reduce((a, b) => _index[a]! <= _index[b]! ? a : b);
      final block = _list[_index[key]!];
      return _rescan = _Place(key, searchTextOf(block), 0, 0);
    }
    if (_capped) return null;
    final frontier = _frontierPlace();
    if (frontier == null) {
      if (_list.isEmpty) return null;
      final block = _list.first;
      return _frontier = _Place(block.key, searchTextOf(block), 0, 0);
    }
    if (!frontier.atEnd) return frontier;
    final i = _index[frontier.key]!;
    if (i + 1 >= _list.length) return null;
    final block = _list[i + 1];
    return _frontier = _Place(block.key, searchTextOf(block), 0, 0);
  }

  bool _forwardDone() {
    final frontier = _frontierPlace();
    if (frontier == null) return _list.isEmpty;
    final i = _index[frontier.key];
    return i != null && i == _list.length - 1 && frontier.atEnd;
  }

  /// A block was scanned to its end.
  void _finish(_Place place) {
    _scanned[place.key] = place.text;
    if (identical(place, _rescan)) {
      _rescan = null;
      _queue.remove(place.key);
    }
  }

  /// Scans [place] for at most [budget] bytes. Returns the bytes read and
  /// whether the scan stopped at the cap.
  (int, bool) _scan(_Place place, int budget) {
    final text = place.text;
    final units = text.length;
    final start = place.unit;
    var end = start;
    var bytes = 0;
    while (end < units) {
      final (length, size) = _charAt(text, end);
      if (bytes + size > budget) break;
      bytes += size;
      end += length;
    }
    slices.add(SearchSlice(place.key, place.byte, place.byte + bytes));
    bytesScanned += bytes;
    final region = text.substring(start, end);
    var from = 0;
    while (true) {
      final p = region.indexOf(_query, from);
      if (p < 0) break;
      if (!_admit(place, start + p)) return (bytes, true);
      from = p + 1;
    }
    if (end >= units) {
      place
        ..unit = units
        ..byte += bytes;
      return (bytes, false);
    }
    // The next slice starts at most the query's length less one byte
    // before this one ended, on a character boundary, so a match across
    // the boundary is found once.
    var back = 0;
    var unit = end;
    while (unit > start) {
      final (length, size) = _charBefore(text, unit);
      if (back + size > _queryBytes - 1) break;
      back += size;
      unit -= length;
    }
    place
      ..unit = unit
      ..byte += bytes - back;
    return (bytes, false);
  }

  /// Takes the match at [at] in [place]'s block. False stops the scan.
  bool _admit(_Place place, int at) {
    final rescanning = identical(place, _rescan);
    if (_count < searchCap) {
      _add(place.key, at);
      if (!rescanning && _count == searchCap) {
        _capped = true;
        _frontier = _after(place, at);
        return false;
      }
      return true;
    }
    if (!rescanning) {
      // Rescans filled the cap: the scan stops before this match.
      _capped = true;
      _frontier = _placeAt(place, at);
      return false;
    }
    // A rescan before the frontier at the cap: a later match gives way.
    final index = _index[place.key]!;
    if (_dropLastAfter(index, at)) {
      _add(place.key, at);
      _capped = true;
      _frontierAfterLast = true;
      _frontier = null;
      return true;
    }
    // Nothing later is left: the scan stops just after the last match.
    final offsets = _matches[place.key];
    _capped = true;
    _frontierAfterLast = false;
    _frontier = offsets == null || offsets.isEmpty
        ? _placeAt(place, at)
        : _after(place, offsets.last);
    _rescan = null;
    _queue.removeWhere((key) => _index[key]! >= index);
    return false;
  }

  void _add(String key, int at) {
    (_matches[key] ??= []).add(at);
    _count++;
    final index = _index[key];
    if (index != null && index > _lastHint) _lastHint = index;
    if (_selected == null && _dropped == null && !_gone) {
      _selected = SearchMatch(key, at);
      _reveal = _selected;
    }
  }

  /// The place just after the match at [at] in [place]'s text.
  _Place _after(_Place place, int at) => _placeAt(
    place,
    math.min(place.text.length, at + _charAt(place.text, at).$1),
  );

  /// The place at UTF-16 offset [unit] of [place]'s text.
  _Place _placeAt(_Place place, int unit) {
    final text = place.text;
    var u = place.unit;
    var byte = place.byte;
    if (unit < u) {
      u = 0;
      byte = 0;
    }
    while (u < unit) {
      final (length, size) = _charAt(text, u);
      byte += size;
      u += length;
    }
    return _Place(place.key, text, unit, byte);
  }

  /// Drops the last retained match when it is after offset [at] of block
  /// [index]. False when there is none.
  bool _dropLastAfter(int index, int at) {
    var i = math.min(_lastHint, _list.length - 1);
    for (; i >= index; i--) {
      final key = _list[i].key;
      final offsets = _matches[key];
      if (offsets == null || offsets.isEmpty) continue;
      if (i == index && offsets.last <= at) return false;
      _lastHint = i;
      final dropped = offsets.removeLast();
      _count--;
      if (offsets.isEmpty) _matches.remove(key);
      if (_selected == SearchMatch(key, dropped)) {
        _selected = null;
        _dropped = (i, dropped);
      }
      return true;
    }
    return false;
  }

  /// The frontier, worked out after matches gave way.
  _Place? _frontierPlace() {
    if (!_frontierAfterLast) return _frontier;
    _frontierAfterLast = false;
    for (var i = _list.length - 1; i >= 0; i--) {
      final block = _list[i];
      final offsets = _matches[block.key];
      if (offsets == null || offsets.isEmpty) continue;
      final text = searchTextOf(block);
      return _frontier = _after(_Place(block.key, text, 0, 0), offsets.last);
    }
    return _frontier = null;
  }

  /// Drops [key]'s matches; a selected one there moves on from [index].
  void _drop(String key, int index) {
    final offsets = _matches.remove(key);
    if (offsets == null) return;
    _count -= offsets.length;
    final selected = _selected;
    if (selected != null && selected.block == key) {
      _selected = null;
      _dropped = (index, selected.offset);
    }
    if (_count < searchCap) _capped = false;
  }

  // Selection.

  /// A dropped selection moves to the next match after where it was, once
  /// the scan has found it or ended.
  void _settleSelection() {
    final dropped = _dropped;
    if (dropped == null) return;
    // Blocks scanned again may hold it still.
    if (_queue.isNotEmpty || _rescan != null) return;
    final (index, offset) = dropped;
    final found = _firstFrom(index, offset);
    if (found != null) {
      _selected = found;
      _dropped = null;
      return;
    }
    if (!working) {
      _dropped = null;
      _gone = true;
    }
  }

  SearchMatch? _firstFrom(int index, int offset) {
    for (var i = math.max(0, index); i < _list.length; i++) {
      final key = _list[i].key;
      final offsets = _matches[key];
      if (offsets == null) continue;
      for (final o in offsets) {
        if (i > index || o >= offset) return SearchMatch(key, o);
      }
    }
    return null;
  }

  SearchMatch? _lastBefore(int index, int offset) {
    for (var i = math.min(index, _list.length - 1); i >= 0; i--) {
      final key = _list[i].key;
      final offsets = _matches[key];
      if (offsets == null) continue;
      for (final o in offsets.reversed) {
        if (i < index || o < offset) return SearchMatch(key, o);
      }
    }
    return null;
  }

  void _move({required bool forward}) {
    _sync();
    if (_count == 0) return;
    final selected = _selected;
    final (index, offset) = selected != null
        ? (_index[selected.block] ?? 0, selected.offset)
        : _dropped ?? (0, -1);
    final SearchMatch? found;
    if (forward) {
      found =
          _firstFrom(index, selected == null ? offset : offset + 1) ??
          _firstFrom(0, 0);
    } else {
      found = _lastBefore(index, offset) ?? _lastBefore(_list.length, 0);
    }
    if (found == null) return;
    _selected = found;
    _dropped = null;
    _gone = false;
    _reveal = found;
  }

  int _rankOf(SearchMatch match) {
    final index = _index[match.block];
    if (index == null) return 0;
    var rank = 0;
    for (final MapEntry(:key, :value) in _matches.entries) {
      final i = _index[key];
      if (i != null && i < index) rank += value.length;
    }
    final offsets = _matches[match.block] ?? const [];
    return rank + offsets.where((o) => o < match.offset).length + 1;
  }
}

/// The UTF-16 length and UTF-8 size of the character at [i].
(int, int) _charAt(String text, int i) {
  if (i >= text.length) return (1, 1);
  final c = text.codeUnitAt(i);
  if (c >= 0xd800 && c <= 0xdbff && i + 1 < text.length) {
    final d = text.codeUnitAt(i + 1);
    if (d >= 0xdc00 && d <= 0xdfff) return (2, 4);
  }
  if (c >= 0xd800 && c <= 0xdfff) return (1, 3);
  return (1, utf8Bytes(c));
}

/// The UTF-16 length and UTF-8 size of the character before [i].
(int, int) _charBefore(String text, int i) {
  final c = text.codeUnitAt(i - 1);
  if (c >= 0xdc00 && c <= 0xdfff && i - 2 >= 0) {
    final h = text.codeUnitAt(i - 2);
    if (h >= 0xd800 && h <= 0xdbff) return (2, 4);
  }
  if (c >= 0xd800 && c <= 0xdfff) return (1, 3);
  return (1, utf8Bytes(c));
}

int _bytesOf(String text) {
  var bytes = 0;
  for (var i = 0; i < text.length;) {
    final (length, size) = _charAt(text, i);
    bytes += size;
    i += length;
  }
  return bytes;
}
