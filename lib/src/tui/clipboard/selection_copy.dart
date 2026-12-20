/// What a copy takes: the selected source text, built a frame at a time
/// and escaped only where the screen escaped it (design D15, D21).
library;

import 'dart:math' as math;

import '../model/result_loader.dart';
import '../model/transcript.dart';
import '../safe_text.dart';
import 'copier.dart';

/// The most text a copy builds in one frame.
const copyFrameBytes = 256 * 1024;

/// The most blocks a copy visits in one frame.
const copyFrameBlocks = 4096;

/// Which part of a block a selection point is in. Text blocks have only
/// [text]; a card has its head, its output lines and its foot, in order.
enum SelectionPart { text, head, output, foot }

/// One end of a selection: a block, the part of it, for card output the
/// result line, and a UTF-16 offset into that part's text.
final class SelectionPoint implements Comparable<SelectionPoint> {
  const SelectionPoint(
    this.block,
    this.offset, {
    this.part = SelectionPart.text,
    this.line = 0,
  });

  /// The block's index in the block list the selection was taken from.
  final int block;
  final SelectionPart part;

  /// The result line, for [SelectionPart.output].
  final int line;
  final int offset;

  @override
  int compareTo(SelectionPoint other) {
    if (block != other.block) return block.compareTo(other.block);
    if (part != other.part) return part.index.compareTo(other.part.index);
    if (line != other.line) return line.compareTo(other.line);
    return offset.compareTo(other.offset);
  }

  @override
  bool operator ==(Object other) =>
      other is SelectionPoint && compareTo(other) == 0;

  @override
  int get hashCode => Object.hash(block, part, line, offset);

  @override
  String toString() => '$block/${part.name}/$line:$offset';
}

/// What a copy reads: the blocks, the generation a resync raises, and the
/// card output the loader holds.
abstract interface class CopySource {
  /// The blocks, in transcript order.
  List<Block> get blocks;

  /// Raised by every resync.
  int get generation;

  /// Whether cards are folded to their tails.
  bool get folded;

  /// The held lines of [handle]'s folded tail, by line number, or null
  /// while none are held.
  Map<int, String>? tailLines(String handle);

  /// Line [line] of [handle], or null when it is not held.
  String? pageLine(String handle, int line);

  /// The result's line count, once known.
  int? totalOf(String handle);
}

/// A [CopySource] over a transcript and its loader.
final class TranscriptCopySource implements CopySource {
  TranscriptCopySource(this.transcript, this._generation);

  final Transcript transcript;
  final int Function() _generation;

  @override
  List<Block> get blocks => transcript.blocks;

  @override
  int get generation => _generation();

  @override
  bool get folded => transcript.folded;

  @override
  Map<int, String>? tailLines(String handle) {
    final shown = transcript.loader.shown(UnitKey.tail(handle));
    if (shown == null) return null;
    return {
      for (final MapEntry(:key, :value) in shown.lines.entries)
        key: value.text,
    };
  }

  @override
  String? pageLine(String handle, int line) {
    final page = (line - 1) ~/ pageLines + 1;
    return transcript.loader
        .shown(UnitKey.page(handle, page))
        ?.lines[line]
        ?.text;
  }

  @override
  int? totalOf(String handle) => transcript.loader.totalOf(handle);
}

/// Whether code point [c] is drawn as a marker in text of [kind].
bool drawnAsMarker(int c, SafeKind kind) {
  if (c == 0x09 || c == 0x0a) return kind == SafeKind.singleLine;
  return c < 0x20 || c == 0x7f || (c >= 0x80 && c <= 0x9f);
}

/// The selected text in both forms at once: as it is, and in the plain
/// escaped form. Which one is handed over is known only at the end.
final class ClipboardText {
  final _raw = StringBuffer();
  final _escaped = StringBuffer();
  var rawBytes = 0;
  var escapedBytes = 0;
  var _rawCharacters = 0;
  var _escapedCharacters = 0;

  /// Whether the text holds a character drawn as a marker.
  var escaped = false;

  /// Adds [text] from [from] to [to], drawn as [kind].
  void add(String text, int from, int to, SafeKind kind) {
    var i = from;
    while (i < to) {
      final unit = text.codeUnitAt(i);
      if (unit >= 0xd800 && unit <= 0xdfff) {
        final paired =
            unit <= 0xdbff &&
            i + 1 < text.length &&
            text.codeUnitAt(i + 1) >= 0xdc00 &&
            text.codeUnitAt(i + 1) <= 0xdfff;
        if (paired) {
          final pair = text.substring(i, i + 2);
          _both(pair, 4);
          i += 2;
        } else {
          escaped = true;
          _raw.writeCharCode(unit);
          rawBytes += 3;
          _rawCharacters++;
          _escape(r'\u{FFFD}');
          i++;
        }
        continue;
      }
      if (unit == 0x5c) {
        _raw.writeCharCode(unit);
        rawBytes++;
        _rawCharacters++;
        _escape(r'\\');
      } else if (drawnAsMarker(unit, kind)) {
        escaped = true;
        _raw.writeCharCode(unit);
        rawBytes += utf8Bytes(unit);
        _rawCharacters++;
        _escape('\\u{${unit.toRadixString(16).toUpperCase().padLeft(4, '0')}}');
      } else {
        _both(String.fromCharCode(unit), utf8Bytes(unit));
      }
      i++;
    }
  }

  /// Adds the line feed between two pieces.
  void separator() => _both('\n', 1);

  void _both(String s, int bytes) {
    _raw.write(s);
    _escaped.write(s);
    rawBytes += bytes;
    escapedBytes += bytes;
    _rawCharacters++;
    _escapedCharacters++;
  }

  void _escape(String s) {
    _escaped.write(s);
    escapedBytes += s.length;
    _escapedCharacters += s.length;
  }

  /// The bytes that would be handed over.
  int get bytes => escaped ? escapedBytes : rawBytes;

  /// The text to hand over.
  PayloadText result() => escaped
      ? PayloadText(
          _escaped.toString(),
          characters: _escapedCharacters,
          escaped: true,
        )
      : PayloadText(_raw.toString(), characters: _rawCharacters);
}

/// One piece of a block's selectable text.
typedef _Piece = ({SelectionPart part, int line, String? text, SafeKind kind});

/// A copy of the text between two selection points.
final class SelectionCopy implements CopyPayload {
  /// A copy of [source] from [start] to [end], [end]'s offset excluded,
  /// taken while [source] had [blocks].
  SelectionCopy(this.source, SelectionPoint start, SelectionPoint end)
    : _start = start.compareTo(end) <= 0 ? start : end,
      _end = start.compareTo(end) <= 0 ? end : start,
      _blocks = source.blocks,
      _generation = source.generation;

  final CopySource source;
  final SelectionPoint _start;
  final SelectionPoint _end;
  List<Block> _blocks;
  final int _generation;
  var _changed = false;

  int _limit = 4 << 20;
  final _text = ClipboardText();
  late int _block = _start.block;
  List<_Piece>? _pieces;
  var _piece = 0;
  int? _offset;
  var _first = true;

  /// What the last frame built: bytes and blocks.
  ({int bytes, int blocks}) lastFrame = (bytes: 0, blocks: 0);

  /// The frames that built text.
  var frames = 0;

  @override
  void begin(int limitBytes) => _limit = limitBytes;

  @override
  bool get changed {
    _check();
    return _changed;
  }

  /// Compares the selected blocks with the source's: a resync, or any
  /// change, removal or eviction between the endpoints, marks the copy
  /// changed.
  void _check() {
    if (_changed) return;
    if (source.generation != _generation) {
      _changed = true;
      return;
    }
    final now = source.blocks;
    if (identical(now, _blocks)) return;
    if (now.length <= _end.block) {
      _changed = true;
      return;
    }
    for (var b = _start.block; b <= _end.block; b++) {
      if (now[b] != _blocks[b]) {
        _changed = true;
        return;
      }
    }
    _blocks = now;
  }

  @override
  PayloadResult? step() {
    if (changed) return const PayloadRefused(CopyNotices.selectionChanged);
    frames++;
    var bytes = 0;
    var blocks = 0;
    try {
      while (_block <= _end.block) {
        if (_pieces == null) {
          if (blocks == copyFrameBlocks) return null;
          blocks++;
          final pieces = _piecesOf(_block);
          if (pieces == null) {
            return const PayloadRefused(CopyNotices.notLoaded);
          }
          _pieces = pieces;
          _piece = 0;
          _offset = null;
        }
        final pieces = _pieces!;
        while (_piece < pieces.length) {
          final piece = pieces[_piece];
          final text = piece.text;
          if (text == null) {
            return const PayloadRefused(CopyNotices.notLoaded);
          }
          if (bytes >= copyFrameBytes) return null;
          final from = _offset ?? _from(piece);
          final to = _to(piece, text);
          if (_offset == null && !_first) _text.separator();
          _first = false;
          final take = _take(text, from, to, copyFrameBytes - bytes);
          _text.add(text, from, take.end, piece.kind);
          bytes += take.bytes;
          if (_text.rawBytes > _limit ||
              (_text.escaped && _text.escapedBytes > _limit)) {
            return PayloadRefused(CopyNotices.tooLarge(_limit));
          }
          if (take.end < to) {
            _offset = take.end;
            return null;
          }
          _offset = null;
          _piece++;
        }
        _pieces = null;
        _block++;
      }
    } finally {
      lastFrame = (bytes: bytes, blocks: blocks);
    }
    if (_text.bytes > _limit) {
      return PayloadRefused(CopyNotices.tooLarge(_limit));
    }
    return _text.result();
  }

  int _from(_Piece piece) =>
      _block == _start.block &&
          piece.part == _start.part &&
          piece.line == _start.line
      ? _start.offset
      : 0;

  int _to(_Piece piece, String text) =>
      _block == _end.block && piece.part == _end.part && piece.line == _end.line
      ? math.min(_end.offset, text.length)
      : text.length;

  /// The pieces of block [b] inside the selection, in order; a card line
  /// not held has null text.
  List<_Piece>? _piecesOf(int b) {
    final block = _blocks[b];
    final card = block.card;
    final pieces = <_Piece>[];
    if (card == null) {
      pieces.add((
        part: SelectionPart.text,
        line: 0,
        text: block.text,
        kind: SafeKind.multiLine,
      ));
    } else {
      pieces.add((
        part: SelectionPart.head,
        line: 0,
        text: cardHead(card),
        kind: SafeKind.singleLine,
      ));
      final handle = card.handle;
      if (handle != null && !card.running) {
        pieces.addAll(_outputOf(handle));
      }
      pieces.add((
        part: SelectionPart.foot,
        line: 0,
        text: cardFoot(card),
        kind: SafeKind.singleLine,
      ));
    }
    return [
      for (final piece in pieces)
        if (_inside(b, piece)) piece,
    ];
  }

  bool _inside(int b, _Piece piece) {
    final at = SelectionPoint(b, 0, part: piece.part, line: piece.line);
    final atStart = SelectionPoint(
      _start.block,
      0,
      part: _start.part,
      line: _start.line,
    );
    final atEnd = SelectionPoint(
      _end.block,
      0,
      part: _end.part,
      line: _end.line,
    );
    return at.compareTo(atStart) >= 0 && at.compareTo(atEnd) <= 0;
  }

  /// A card's output lines as drawn: the held tail lines when folded,
  /// every line of every page when not.
  Iterable<_Piece> _outputOf(String handle) sync* {
    if (source.folded) {
      final lines = source.tailLines(handle);
      if (lines == null) {
        yield (
          part: SelectionPart.output,
          line: 0,
          text: null,
          kind: SafeKind.multiLine,
        );
        return;
      }
      for (final MapEntry(key: line, value: text) in lines.entries) {
        yield (
          part: SelectionPart.output,
          line: line,
          text: text,
          kind: SafeKind.multiLine,
        );
      }
      return;
    }
    final total = source.totalOf(handle);
    if (total == null) {
      yield (
        part: SelectionPart.output,
        line: 1,
        text: null,
        kind: SafeKind.multiLine,
      );
      return;
    }
    for (var line = 1; line <= total; line++) {
      yield (
        part: SelectionPart.output,
        line: line,
        text: source.pageLine(handle, line),
        kind: SafeKind.multiLine,
      );
    }
  }
}

/// [text] from [from] towards [to], within [budget] UTF-8 bytes, ending on
/// a character boundary. At least one character is taken.
({int end, int bytes}) _take(String text, int from, int to, int budget) {
  var i = from;
  var bytes = 0;
  while (i < to) {
    final unit = text.codeUnitAt(i);
    final pair =
        unit >= 0xd800 &&
        unit <= 0xdbff &&
        i + 1 < to &&
        text.codeUnitAt(i + 1) >= 0xdc00 &&
        text.codeUnitAt(i + 1) <= 0xdfff;
    final size = pair ? 4 : utf8Bytes(unit);
    if (bytes + size > budget && i > from) break;
    bytes += size;
    i += pair ? 2 : 1;
  }
  return (end: i, bytes: bytes);
}

/// The source character under [column] of the logical line of [text] that
/// runs from [lineStart] to [lineEnd], drawn as [kind]: its start and end
/// offsets, the end taking any zero-width marks after it. Past the line's
/// end both are [lineEnd].
({int start, int end}) characterAt(
  String text,
  int lineStart,
  int lineEnd,
  SafeKind kind,
  int column,
) {
  var columns = 0;
  var i = lineStart;
  while (i < lineEnd) {
    final (width, size) = _cell(text, i, lineEnd, kind, columns);
    if (column < columns + width) {
      var end = i + size;
      while (end < lineEnd) {
        final c = text.codeUnitAt(end);
        if (!isZeroWidth(c)) break;
        end++;
      }
      return (start: i, end: end);
    }
    columns += width;
    i += size;
  }
  return (start: lineEnd, end: lineEnd);
}

/// The columns of [text] from [lineStart] to [to], drawn as [kind].
int columnsOf(String text, int lineStart, int to, SafeKind kind) {
  var columns = 0;
  var i = lineStart;
  while (i < to) {
    final (width, size) = _cell(text, i, to, kind, columns);
    columns += width;
    i += size;
  }
  return columns;
}

/// The columns and code units of the character at [i], at line column
/// [columns].
(int, int) _cell(String text, int i, int end, SafeKind kind, int columns) {
  final unit = text.codeUnitAt(i);
  if (unit >= 0xd800 && unit <= 0xdfff) {
    final paired =
        unit <= 0xdbff &&
        i + 1 < end &&
        text.codeUnitAt(i + 1) >= 0xdc00 &&
        text.codeUnitAt(i + 1) <= 0xdfff;
    if (!paired) return (surrogateMarker.length, 1);
    final c =
        0x10000 + ((unit - 0xd800) << 10) + (text.codeUnitAt(i + 1) - 0xdc00);
    return (codePointColumns(c), 2);
  }
  if (kind == SafeKind.multiLine && unit == 0x09) return (4 - columns % 4, 1);
  if (drawnAsMarker(unit, kind)) return (controlMarker(unit).length, 1);
  return (codePointColumns(unit), 1);
}
