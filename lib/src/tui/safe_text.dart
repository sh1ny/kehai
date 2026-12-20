/// The one form every untrusted text takes on its way to the terminal
/// (design D21).
///
/// Control characters other than tab and line feed, DEL and lone surrogates
/// never reach the renderer: each becomes a marker run, drawn in reverse
/// video. Nothing else is ever drawn that way, so a marker cannot be confused
/// with the same notation typed literally. Tab and line feed depend on the
/// kind of text: laid out in multi-line text, markers in single-line text.
library;

/// How a text is laid out.
enum SafeKind {
  /// Model text, tool output, previews, the sensorium: line feeds start
  /// lines and tabs expand to the next multiple of 4 columns.
  multiLine,

  /// A target, a tool argument, a command, a path, a title: line feed and
  /// tab are markers like every other control character.
  singleLine,
}

/// A piece of safe text: source text, or one marker.
final class SafeRun {
  const SafeRun(this.text, {this.marker = false});

  final String text;

  /// Whether this run is a marker, drawn in reverse video.
  final bool marker;

  @override
  bool operator ==(Object other) =>
      other is SafeRun && other.text == text && other.marker == marker;

  @override
  int get hashCode => Object.hash(text, marker);

  @override
  String toString() => marker ? '[$text]' : text;
}

/// The marker for an ESC.
const escMarker = '␛';

/// The marker for a lone surrogate.
const surrogateMarker = '\uFFFD';

/// The marker text for control character [c].
String controlMarker(int c) => c == 0x1b
    ? escMarker
    : '\\u{${c.toRadixString(16).toUpperCase().padLeft(4, '0')}}';

bool _isControl(int c) => c < 0x20 || c == 0x7f || (c >= 0x80 && c <= 0x9f);

/// The terminal columns code point [c] takes: 2 for wide characters, 0 for
/// combining marks and joiners, 1 otherwise.
int codePointColumns(int c) {
  if (isZeroWidth(c)) return 0;
  return isWide(c) ? 2 : 1;
}

/// Combining marks, variation selectors and the zero-width joiner.
bool isZeroWidth(int c) =>
    (c >= 0x300 && c <= 0x36f) ||
    (c >= 0x1ab0 && c <= 0x1aff) ||
    (c >= 0x1dc0 && c <= 0x1dff) ||
    (c >= 0x20d0 && c <= 0x20ff) ||
    (c >= 0xfe20 && c <= 0xfe2f) ||
    c == 0x200d ||
    (c >= 0xfe00 && c <= 0xfe0f);

/// East Asian wide and fullwidth characters, and emoji.
bool isWide(int c) =>
    (c >= 0x1100 && c <= 0x115f) ||
    (c >= 0x2e80 && c <= 0xa4cf) ||
    (c >= 0xac00 && c <= 0xd7a3) ||
    (c >= 0xf900 && c <= 0xfaff) ||
    (c >= 0xfe30 && c <= 0xfe4f) ||
    (c >= 0xff00 && c <= 0xff60) ||
    (c >= 0xffe0 && c <= 0xffe6) ||
    (c >= 0x1f300 && c <= 0x1faff) ||
    (c >= 0x20000 && c <= 0x3fffd);

/// The columns [runs] take on one row.
int runColumns(List<SafeRun> runs) {
  var n = 0;
  for (final run in runs) {
    for (final c in run.text.runes) {
      n += codePointColumns(c);
    }
  }
  return n;
}

final class _Line {
  final runs = <SafeRun>[];
  final _text = StringBuffer();
  var columns = 0;

  void text(String s, int width) {
    _text.write(s);
    columns += width;
  }

  void marker(String s) {
    _end();
    runs.add(SafeRun(s, marker: true));
    columns += s.length;
  }

  void _end() {
    if (_text.isEmpty) return;
    runs.add(SafeRun(_text.toString()));
    _text.clear();
  }

  List<SafeRun> done() {
    _end();
    return runs;
  }
}

/// [text] as lines of runs. Single-line text always gives one line.
List<List<SafeRun>> safeLines(String text, SafeKind kind) {
  final lines = <List<SafeRun>>[];
  var line = _Line();
  final units = text.length;
  for (var i = 0; i < units; i++) {
    var c = text.codeUnitAt(i);
    if (c >= 0xd800 && c <= 0xdfff) {
      final paired =
          c <= 0xdbff &&
          i + 1 < units &&
          text.codeUnitAt(i + 1) >= 0xdc00 &&
          text.codeUnitAt(i + 1) <= 0xdfff;
      if (!paired) {
        line.marker(surrogateMarker);
        continue;
      }
      c = 0x10000 + ((c - 0xd800) << 10) + (text.codeUnitAt(i + 1) - 0xdc00);
      line.text(text.substring(i, i + 2), codePointColumns(c));
      i++;
      continue;
    }
    if (kind == SafeKind.multiLine && c == 0x0a) {
      lines.add(line.done());
      line = _Line();
      continue;
    }
    if (kind == SafeKind.multiLine && c == 0x09) {
      final spaces = 4 - line.columns % 4;
      line.text(' ' * spaces, spaces);
      continue;
    }
    if (_isControl(c)) {
      line.marker(controlMarker(c));
      continue;
    }
    line.text(String.fromCharCode(c), codePointColumns(c));
  }
  lines.add(line.done());
  return lines;
}

/// [text] as the runs of one row: single-line text.
List<SafeRun> safeRow(String text) =>
    safeLines(text, SafeKind.singleLine).single;

/// The plain form for the exit printout: every literal backslash doubled,
/// every control character but tab and line feed as `\u{XXXX}`, and a lone
/// surrogate as `\u{FFFD}`.
String safePlain(String text) {
  final out = StringBuffer();
  final units = text.length;
  for (var i = 0; i < units; i++) {
    final c = text.codeUnitAt(i);
    if (c >= 0xd800 && c <= 0xdfff) {
      final paired =
          c <= 0xdbff &&
          i + 1 < units &&
          text.codeUnitAt(i + 1) >= 0xdc00 &&
          text.codeUnitAt(i + 1) <= 0xdfff;
      if (paired) {
        out.write(text.substring(i, i + 2));
        i++;
      } else {
        out.write(r'\u{FFFD}');
      }
    } else if (c == 0x5c) {
      out.write(r'\\');
    } else if (c != 0x09 && c != 0x0a && _isControl(c)) {
      out.write('\\u{${c.toRadixString(16).toUpperCase().padLeft(4, '0')}}');
    } else {
      out.writeCharCode(c);
    }
  }
  return out.toString();
}

/// [line] cut into rows of at most [width] columns. A marker is never split:
/// one that does not fit the rest of a row starts the next. An empty line
/// is one empty row.
List<List<SafeRun>> wrapRow(List<SafeRun> line, int width) {
  final rows = <List<SafeRun>>[];
  var row = <SafeRun>[];
  var columns = 0;
  final text = StringBuffer();

  void endText() {
    if (text.isEmpty) return;
    row.add(SafeRun(text.toString()));
    text.clear();
  }

  void endRow() {
    endText();
    rows.add(row);
    row = <SafeRun>[];
    columns = 0;
  }

  for (final run in line) {
    if (run.marker) {
      final w = run.text.length;
      if (columns > 0 && columns + w > width) endRow();
      endText();
      row.add(run);
      columns += w;
      continue;
    }
    for (final c in run.text.runes) {
      final w = codePointColumns(c);
      if (w > 0 && columns + w > width) endRow();
      text.writeCharCode(c);
      columns += w;
    }
  }
  endRow();
  return rows;
}

/// Every line of [text] of [kind], wrapped to [width].
List<List<SafeRun>> safeRows(String text, SafeKind kind, int width) => [
  for (final line in safeLines(text, kind)) ...wrapRow(line, width),
];

/// The plain text of [row], markers included.
String rowText(List<SafeRun> row) => row.map((r) => r.text).join();
