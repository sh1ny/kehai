/// The composer's draft: its text, the paste chips in it and the cursor
/// (design D5, D14).
///
/// The text is always the expanded text, the one a send would carry. A chip
/// is a range of it drawn as one label; the cursor never stands inside a
/// chip, so a chip is moved over, deleted and expanded as a unit.
library;

import 'package:characters/characters.dart';

/// The UTF-8 length of [s], counted without encoding it.
///
/// A lone surrogate counts 3, the length of the replacement character the
/// encoder writes for it.
int utf8Length(String s) {
  var n = 0;
  final units = s.length;
  for (var i = 0; i < units; i++) {
    final c = s.codeUnitAt(i);
    if (c < 0x80) {
      n += 1;
    } else if (c < 0x800) {
      n += 2;
    } else if (c >= 0xd800 && c <= 0xdbff && i + 1 < units) {
      final next = s.codeUnitAt(i + 1);
      if (next >= 0xdc00 && next <= 0xdfff) {
        n += 4;
        i++;
      } else {
        n += 3;
      }
    } else {
      n += 3;
    }
  }
  return n;
}

/// A paste longer than 10 lines or 2,000 characters.
bool isLargePaste(String text) {
  if (text.length > 2000 && text.characters.length > 2000) return true;
  return _lineCount(text) > 10;
}

int _lineCount(String text) {
  if (text.isEmpty) return 0;
  var lines = 1;
  for (var i = 0; i < text.length; i++) {
    if (text.codeUnitAt(i) == 0x0a) lines++;
  }
  // A trailing newline ends the last line rather than starting another.
  if (text.codeUnitAt(text.length - 1) == 0x0a) lines--;
  return lines;
}

/// A paste shown as one label in the composer.
final class Chip {
  Chip._(this.start, this.end, this.lines, this.chars);

  /// A chip for [text] inserted at [start].
  factory Chip.of(String text, int start) => Chip._(
    start,
    start + text.length,
    _lineCount(text),
    text.characters.length,
  );

  /// The chip's range of the draft's text, in UTF-16 code units.
  int start;
  int end;

  /// Its line and character counts, fixed when it was pasted.
  final int lines;
  final int chars;

  /// The label the composer draws in its place.
  String get label => note == null
      ? '[paste: $lines lines, $chars chars]'
      : '[paste: $lines lines, $chars chars · $note]';

  /// What the chip's label adds, such as the command a paste starts with.
  String? note;

  Chip _copy() => Chip._(start, end, lines, chars);
}

/// A draft set aside whole: the cleared-draft slot.
final class SavedDraft {
  SavedDraft._(this.text, this._chips, this.bytes);

  /// The expanded text.
  final String text;
  final List<Chip> _chips;

  /// Its UTF-8 length.
  final int bytes;
}

/// The text being edited in the composer.
final class Draft {
  String _text = '';
  final List<Chip> _chips = [];
  int _cursor = 0;
  int _bytes = 0;
  int _revision = 0;

  /// The expanded text, chips included byte for byte.
  String get text => _text;

  /// The cursor, as a UTF-16 offset into [text].
  int get cursor => _cursor;

  /// The UTF-8 length of [text].
  int get bytes => _bytes;

  /// Raised by every change of the text, never by a cursor move.
  int get revision => _revision;

  bool get isEmpty => _text.isEmpty;

  /// Whether the draft holds a chip.
  bool get hasChip => _chips.isNotEmpty;

  /// The chips, in text order.
  List<Chip> get chips => List.unmodifiable(_chips);

  /// The text as the composer draws it, each chip as its label.
  String get drawn {
    if (_chips.isEmpty) return _text;
    final out = StringBuffer();
    var at = 0;
    for (final chip in _chips) {
      out
        ..write(_text.substring(at, chip.start))
        ..write(chip.label);
      at = chip.end;
    }
    out.write(_text.substring(at));
    return out.toString();
  }

  /// The cursor's offset in [drawn].
  int get drawnCursor {
    var shift = 0;
    for (final chip in _chips) {
      if (chip.end > _cursor) break;
      shift += chip.label.length - (chip.end - chip.start);
    }
    return _cursor + shift;
  }

  /// Whether the cursor is on the draft's first row.
  bool get onFirstRow => !_text.substring(0, _cursor).contains('\n');

  /// Whether the cursor is on the draft's last row.
  bool get onLastRow => !_text.substring(_cursor).contains('\n');

  void _changed() => _revision++;

  /// Replaces the whole draft with [text], the cursor at its end.
  void replace(String text) {
    _text = text;
    _chips.clear();
    _cursor = text.length;
    _bytes = utf8Length(text);
    _changed();
  }

  /// Empties the draft.
  void clear() => replace('');

  /// The whole draft, set aside.
  SavedDraft save() =>
      SavedDraft._(_text, [for (final c in _chips) c._copy()], _bytes);

  /// Replaces the draft with [saved], the cursor at its end.
  void restore(SavedDraft saved) {
    _text = saved.text;
    _chips
      ..clear()
      ..addAll([for (final c in saved._chips) c._copy()]);
    _cursor = _text.length;
    _bytes = saved.bytes;
    _changed();
  }

  /// Inserts [s] at the cursor, as one chip when [chip] is set.
  void insert(String s, {bool chip = false}) {
    if (s.isEmpty) return;
    final at = _cursor;
    _shift(at, s.length);
    _text = _text.substring(0, at) + s + _text.substring(at);
    if (chip) {
      final added = Chip.of(s, at);
      final index = _chips.indexWhere((c) => c.start >= added.end);
      _chips.insert(index < 0 ? _chips.length : index, added);
    }
    _cursor = at + s.length;
    _bytes += utf8Length(s);
    _changed();
  }

  /// The UTF-8 bytes [prepend] would add for [s].
  int prependBytes(String s) => utf8Length(s) + (_text.isEmpty ? 0 : 2);

  /// Puts [s] in front of the draft, a blank line between them.
  void prepend(String s) {
    final joined = _text.isEmpty ? s : '$s\n\n';
    _shift(0, joined.length);
    _text = joined + _text;
    _cursor += joined.length;
    _bytes += utf8Length(joined);
    _changed();
  }

  /// Replaces the first [count] code units with [s]; the chips after them
  /// stay, and so does the cursor's place in the text after them.
  void spliceFront(int count, String s) {
    if (count == 0 && s.isEmpty) return;
    final removed = _text.substring(0, count);
    _chips.removeWhere((c) => c.start < count);
    _shift(count, s.length - count);
    _text = s + _text.substring(count);
    _cursor = _cursor >= count ? _cursor - count + s.length : s.length;
    _bytes += utf8Length(s) - utf8Length(removed);
    _changed();
  }

  void _shift(int from, int by) {
    for (final c in _chips) {
      if (c.start >= from) {
        c.start += by;
        c.end += by;
      }
    }
  }

  Chip? _chipEndingAt(int at) {
    for (final c in _chips) {
      if (c.end == at) return c;
    }
    return null;
  }

  Chip? _chipStartingAt(int at) {
    for (final c in _chips) {
      if (c.start == at) return c;
    }
    return null;
  }

  void _remove(int start, int end) {
    if (end <= start) return;
    _bytes -= utf8Length(_text.substring(start, end));
    _text = _text.substring(0, start) + _text.substring(end);
    _chips.removeWhere((c) => c.start >= start && c.end <= end);
    _shift(end, start - end);
    if (_cursor >= end) {
      _cursor -= end - start;
    } else if (_cursor > start) {
      _cursor = start;
    }
    _changed();
  }

  int _previous(int at) {
    final chip = _chipEndingAt(at);
    if (chip != null) return chip.start;
    final range = CharacterRange.at(_text, at);
    return range.moveBack() ? range.stringBeforeLength : at;
  }

  int _next(int at) {
    final chip = _chipStartingAt(at);
    if (chip != null) return chip.end;
    final range = CharacterRange.at(_text, at);
    return range.moveNext()
        ? range.stringBeforeLength + range.current.length
        : at;
  }

  /// Backspace: the character or the whole chip before the cursor.
  bool deleteBackward() {
    if (_cursor == 0) return false;
    _remove(_previous(_cursor), _cursor);
    return true;
  }

  /// Delete: the character or the whole chip after the cursor.
  bool deleteForward() {
    if (_cursor == _text.length) return false;
    _remove(_cursor, _next(_cursor));
    return true;
  }

  void moveLeft() => _cursor = _cursor == 0 ? 0 : _previous(_cursor);

  void moveRight() =>
      _cursor = _cursor == _text.length ? _cursor : _next(_cursor);

  bool _isSpace(int at) {
    if (_chipStartingAt(at) != null) return false;
    final c = _text.codeUnitAt(at);
    return c == 0x20 || c == 0x09 || c == 0x0a;
  }

  int _wordStartBefore(int at) {
    var i = at;
    while (i > 0 && _isSpace(_previous(i))) {
      i = _previous(i);
    }
    while (i > 0 && !_isSpace(_previous(i))) {
      final before = _previous(i);
      // A chip is a word of its own.
      if (_chipStartingAt(before) != null) return before;
      if (_chipEndingAt(before) != null) return i;
      i = before;
    }
    return i;
  }

  int _wordEndAfter(int at) {
    var i = at;
    while (i < _text.length && _isSpace(i)) {
      i = _next(i);
    }
    while (i < _text.length && !_isSpace(i)) {
      if (_chipStartingAt(i) != null) return i == at ? _next(i) : i;
      i = _next(i);
      if (_chipEndingAt(i) != null) return i;
    }
    return i;
  }

  void wordLeft() => _cursor = _wordStartBefore(_cursor);

  void wordRight() => _cursor = _wordEndAfter(_cursor);

  /// Deletes back to the start of the word before the cursor.
  bool deleteWordBackward() {
    final start = _wordStartBefore(_cursor);
    if (start == _cursor) return false;
    _remove(start, _cursor);
    return true;
  }

  void lineStart() {
    final newline = _text.lastIndexOf('\n', _cursor == 0 ? 0 : _cursor - 1);
    _cursor = _cursor == 0 || newline < 0 ? 0 : newline + 1;
    _snap();
  }

  void lineEnd() {
    final newline = _text.indexOf('\n', _cursor);
    _cursor = newline < 0 ? _text.length : newline;
    _snap();
  }

  /// Moves to the row above at the same column; false on the first row.
  bool rowUp() {
    if (onFirstRow) return false;
    final start = _text.lastIndexOf('\n', _cursor - 1) + 1;
    final column = _cursor - start;
    final previousStart = start < 2
        ? 0
        : _text.lastIndexOf('\n', start - 2) + 1;
    final previousLength = start - 1 - previousStart;
    _cursor =
        previousStart + (column < previousLength ? column : previousLength);
    _snap();
    return true;
  }

  /// Moves to the row below at the same column; false on the last row.
  bool rowDown() {
    if (onLastRow) return false;
    final start = _cursor == 0 ? 0 : _text.lastIndexOf('\n', _cursor - 1) + 1;
    final column = _cursor - start;
    final nextStart = _text.indexOf('\n', _cursor) + 1;
    final nextEnd = _text.indexOf('\n', nextStart);
    final nextLength = (nextEnd < 0 ? _text.length : nextEnd) - nextStart;
    _cursor = nextStart + (column < nextLength ? column : nextLength);
    _snap();
    return true;
  }

  /// Moves the cursor to the draft's start.
  void home() => _cursor = 0;

  /// Moves a cursor inside a chip or a character to the boundary before it.
  void _snap() {
    for (final c in _chips) {
      if (_cursor > c.start && _cursor < c.end) {
        _cursor = c.start;
        return;
      }
    }
    final range = CharacterRange.at(_text, _cursor);
    _cursor = range.stringBeforeLength;
  }

  /// Alt+E: turns the chip just before the cursor into ordinary text.
  bool expandChipBeforeCursor() {
    final chip = _chipEndingAt(_cursor);
    if (chip == null) return false;
    _chips.remove(chip);
    _changed();
    return true;
  }
}
