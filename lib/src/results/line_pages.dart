/// Raw line pages of a stored result, for the RPC `result` command (design
/// D13, ADR 0020).
///
/// The page holds the stored lines as strings, below the model-facing
/// composer: no header, no paging line. Stored bytes are never changed; the
/// one cut this reader makes is for transport only.
library;

import 'dart:convert';
import 'dart:io';

/// The most lines one page holds.
const int pageLineCap = 400;

/// The most bytes the JSON-encoded `lines` array of a page takes.
const int pageByteCap = 64 * 1024;

/// The size of one read from the stored file.
const int pageChunkBytes = 64 * 1024;

/// A source of a stored result's bytes, read in order.
abstract interface class ResultChunks {
  /// Reads up to [maxBytes] more bytes; an empty list at the end.
  Future<List<int>> read(int maxBytes);

  /// Releases the source.
  Future<void> close();
}

/// Opens [file] as a [ResultChunks].
Future<ResultChunks> openResultChunks(File file) async =>
    _FileChunks(await file.open());

final class _FileChunks implements ResultChunks {
  _FileChunks(this._file);

  final RandomAccessFile _file;

  @override
  Future<List<int>> read(int maxBytes) => _file.read(maxBytes);

  @override
  Future<void> close() => _file.close();
}

/// One page of raw lines.
final class LinePage {
  /// Creates a page.
  const LinePage({
    required this.lines,
    required this.from,
    required this.total,
    this.cut = false,
  });

  /// The lines, without their line ends.
  final List<String> lines;

  /// The number of the first line asked for.
  final int from;

  /// The result's line count.
  final int total;

  /// Whether the page's only line was cut to fit [pageByteCap].
  final bool cut;

  /// The number of the last line held; `from - 1` for an empty page.
  int get last => from + lines.length - 1;
}

/// Thrown by [readLinePage] when its `stopped` check says to stop.
final class LineReadStopped implements Exception {
  /// Creates the signal.
  const LineReadStopped();
}

/// The first line a read asks for: [from] itself when positive, else counted
/// from the end of [total] lines and clamped to line 1.
int resolveStart(int from, int total) {
  if (from > 0) return from;
  final start = total + from + 1;
  return start < 1 ? 1 : start;
}

/// Reads up to [count] lines of [source] starting at line [from] (1-based).
///
/// Lines are numbered by LF bytes. A CR directly before an LF is dropped with
/// it, even when the two arrive in different chunks; any other CR stays in
/// the line. Each line is decoded with one incremental UTF-8 decoder that
/// keeps its state across chunks and turns malformed input into U+FFFD.
///
/// The page stops at [count] lines (at most [pageLineCap]) or before the line
/// that would take the JSON-encoded `lines` array past [maxBytes]. A first
/// line too long on its own is cut after the last whole character that fits,
/// with [LinePage.cut] set. At most the kept text and one chunk of the file
/// are held: the read stops at the cut. [total] is the stored line count,
/// taken from the descriptor.
///
/// [stopped] is checked around every chunk; when it holds the read throws
/// [LineReadStopped].
Future<LinePage> readLinePage(
  ResultChunks source, {
  required int from,
  required int count,
  required int total,
  int maxBytes = pageByteCap,
  bool Function()? stopped,
}) async {
  final limit = count < pageLineCap ? count : pageLineCap;
  final page = _PageBuilder(limit, maxBytes);
  var line = 1;
  _LineDecoder? current;
  var heldCr = false;

  void check() {
    if (stopped?.call() ?? false) throw const LineReadStopped();
  }

  while (!page.full) {
    check();
    final chunk = await source.read(pageChunkBytes);
    check();
    if (chunk.isEmpty) break;
    var i = 0;
    while (i < chunk.length && !page.full) {
      final lf = chunk.indexOf(0x0a, i);
      if (line < from) {
        if (lf < 0) break;
        line++;
        i = lf + 1;
        continue;
      }
      final decoder = current ??= _LineDecoder(page);
      final end = lf < 0 ? chunk.length : lf;
      if (heldCr) {
        heldCr = false;
        // A CR held at the end of the last chunk is content unless this
        // chunk starts the LF that ends its line.
        if (end > i || lf < 0) decoder.feed(const [0x0d]);
      }
      var segmentEnd = end;
      if (segmentEnd > i && chunk[segmentEnd - 1] == 0x0d) {
        segmentEnd--;
        // Before an LF the CR is dropped; at a chunk end it waits for the
        // next byte.
        if (lf < 0) heldCr = true;
      }
      if (segmentEnd > i) decoder.feed(chunk.sublist(i, segmentEnd));
      if (page.full) break;
      if (lf < 0) {
        i = chunk.length;
        continue;
      }
      decoder.finish();
      current = null;
      line++;
      i = lf + 1;
    }
  }
  if (!page.full && current != null) {
    if (heldCr) current.feed(const [0x0d]);
    if (!page.full) current.finish();
  }
  return LinePage(lines: page.lines, from: from, total: total, cut: page.cut);
}

/// The lines of a page so far and the encoded bytes they take.
final class _PageBuilder {
  _PageBuilder(this.limit, this.maxBytes);

  final int limit;
  final int maxBytes;
  final List<String> lines = [];

  /// The encoded size of the array so far: `[`, `]` and the commas.
  int used = 2;
  bool cut = false;

  /// Set when the page can take no more: [limit] lines, a cut line, or a
  /// line that did not fit.
  bool full = false;

  /// The bytes left for the line being decoded, its quotes included.
  int get room => maxBytes - used - (lines.isEmpty ? 0 : 1);

  void add(String line, int cost) {
    used += cost + (lines.isEmpty ? 0 : 1);
    lines.add(line);
    if (lines.length >= limit) full = true;
  }
}

/// Decodes one line, keeping only the text that still fits its page.
final class _LineDecoder implements Sink<String> {
  _LineDecoder(this._page) {
    _bytes = const Utf8Decoder(allowMalformed: true)
        .startChunkedConversion(this);
  }

  final _PageBuilder _page;
  late final ByteConversionSink _bytes;
  final StringBuffer _text = StringBuffer();

  /// The encoded size of the line so far, its quotes included.
  int _cost = 2;
  bool _over = false;

  void feed(List<int> bytes) {
    if (_over) return;
    _bytes.add(bytes);
  }

  /// Ends the line: the decoder flushes, and the line joins the page when it
  /// fits.
  void finish() {
    if (!_over) _bytes.close();
    if (_over) return;
    _page.add(_text.toString(), _cost);
  }

  @override
  void close() {}

  /// Takes decoded text; past the page's room it stops the page.
  @override
  void add(String data) => _take(data);

  void _take(String data) {
    if (_over) return;
    final room = _page.room;
    for (final rune in data.runes) {
      final cost = _encodedSize(rune);
      if (_cost + cost > room) {
        _over = true;
        _page.full = true;
        if (_page.lines.isEmpty) {
          // A first line too long on its own is cut here; anything later
          // starts the next read.
          _page
            ..cut = true
            ..add(_text.toString(), _cost);
        }
        return;
      }
      _cost += cost;
      _text.writeCharCode(rune);
    }
  }
}

/// The bytes [rune] takes in a JSON string sent as UTF-8.
int _encodedSize(int rune) {
  if (rune == 0x22 || rune == 0x5c) return 2;
  if (rune < 0x20) {
    return switch (rune) {
      0x08 || 0x09 || 0x0a || 0x0c || 0x0d => 2,
      _ => 6,
    };
  }
  if (rune < 0x80) return 1;
  if (rune < 0x800) return 2;
  if (rune < 0x10000) return 3;
  return 4;
}
