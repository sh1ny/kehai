/// Tokens the input reader hands to the decoder, and the events the decoder
/// emits.
///
/// This library and the rest of `lib/src/tui/input/` import nothing from
/// Kehai, so the input layer can become a package of its own later.
library;

/// A unit the reader sends to the decoder, in acquisition order.
sealed class InputToken {
  const InputToken();
}

/// Bytes the reader acquired, as one or more segments.
final class BytesToken extends InputToken {
  const BytesToken(this.segments);

  /// Convenience for one segment.
  BytesToken.of(
    List<int> bytes, {
    Duration time = Duration.zero,
    bool afterStall = false,
  }) : segments = [Segment(bytes, time: time, afterStall: afterStall)];

  final List<Segment> segments;
}

/// Bytes from one read, stamped with the time that read acquired them.
final class Segment {
  const Segment(
    this.bytes, {
    this.time = Duration.zero,
    this.afterStall = false,
  });

  final List<int> bytes;

  /// When the read that produced these bytes acquired them, on the reader's
  /// injected clock.
  final Duration time;

  /// Whether the read came after a handoff-credit stall and before the
  /// reader saw the terminal's input empty.
  final bool afterStall;
}

/// A held trailing ESC that nothing followed within the wait.
///
/// It stands for the ESC byte itself: the reader sends it instead of the ESC.
final class EscTimeoutToken extends InputToken {
  const EscTimeoutToken({this.time = Duration.zero, this.afterStall = false});

  /// The held ESC's acquisition time.
  final Duration time;
  final bool afterStall;
}

/// A terminal size change, in acquisition order.
final class ResizeToken extends InputToken {
  const ResizeToken(this.columns, this.rows);

  final int columns;
  final int rows;
}

/// What the decoder emits.
sealed class InputEvent {
  const InputEvent();
}

/// Keys the decoder names. Printable keys use [Key.char].
enum Key {
  char,
  enter,
  tab,
  backspace,
  escape,
  up,
  down,
  left,
  right,
  home,
  end,
  pageUp,
  pageDown,
  insert,
  delete,
  f1,
  f2,
  f3,
  f4,
  f5,
  f6,
  f7,
  f8,
  f9,
  f10,
  f11,
  f12,
}

/// One key press.
final class KeyEvent extends InputEvent {
  const KeyEvent(
    this.key, {
    this.char,
    this.shift = false,
    this.alt = false,
    this.ctrl = false,
    this.time = Duration.zero,
    this.afterStall = false,
  });

  final Key key;

  /// The character for [Key.char]: one Unicode scalar value. For a Ctrl
  /// chord it is the lowercase letter, so Ctrl+C is `char: 'c', ctrl: true`.
  final String? char;
  final bool shift;
  final bool alt;
  final bool ctrl;

  /// The acquisition time of the segment that held the key's first byte.
  final Duration time;

  /// The stall mark of the segment that held the key's first byte.
  final bool afterStall;

  @override
  bool operator ==(Object other) =>
      other is KeyEvent &&
      other.key == key &&
      other.char == char &&
      other.shift == shift &&
      other.alt == alt &&
      other.ctrl == ctrl &&
      other.time == time &&
      other.afterStall == afterStall;

  @override
  int get hashCode =>
      Object.hash(key, char, shift, alt, ctrl, time, afterStall);

  @override
  String toString() {
    final mods = [if (ctrl) 'ctrl', if (alt) 'alt', if (shift) 'shift'];
    final name = key == Key.char ? 'char(${_show(char ?? '')})' : key.name;
    final stall = afterStall ? ' after-stall' : '';
    return 'Key(${[...mods, name].join('+')} @${time.inMilliseconds}ms$stall)';
  }
}

/// One bracketed paste, with CR LF and lone CR changed to LF.
final class PasteEvent extends InputEvent {
  const PasteEvent(this.text);

  final String text;

  @override
  bool operator ==(Object other) => other is PasteEvent && other.text == text;

  @override
  int get hashCode => text.hashCode;

  @override
  String toString() {
    final shown = text.length > 40
        ? '${_show(text.substring(0, 40))}…'
        : _show(text);
    return 'Paste(${text.length} chars: $shown)';
  }
}

/// A paste over the size bound, discarded whole.
final class PasteTooLargeEvent extends InputEvent {
  const PasteTooLargeEvent(this.limitBytes);

  final int limitBytes;

  @override
  bool operator ==(Object other) =>
      other is PasteTooLargeEvent && other.limitBytes == limitBytes;

  @override
  int get hashCode => limitBytes.hashCode;

  @override
  String toString() => 'PasteTooLarge($limitBytes)';
}

final class ResizeEvent extends InputEvent {
  const ResizeEvent(this.columns, this.rows);

  final int columns;
  final int rows;

  @override
  bool operator ==(Object other) =>
      other is ResizeEvent && other.columns == columns && other.rows == rows;

  @override
  int get hashCode => Object.hash(columns, rows);

  @override
  String toString() => 'Resize(${columns}x$rows)';
}

enum MouseAction { press, release, move, wheelUp, wheelDown }

/// An SGR mouse report. Columns and rows count from 1, as the terminal
/// reports them.
final class MouseEvent extends InputEvent {
  const MouseEvent(
    this.action, {
    required this.button,
    required this.column,
    required this.row,
    this.shift = false,
    this.alt = false,
    this.ctrl = false,
  });

  final MouseAction action;
  final int button;
  final int column;
  final int row;
  final bool shift;
  final bool alt;
  final bool ctrl;

  @override
  bool operator ==(Object other) =>
      other is MouseEvent &&
      other.action == action &&
      other.button == button &&
      other.column == column &&
      other.row == row &&
      other.shift == shift &&
      other.alt == alt &&
      other.ctrl == ctrl;

  @override
  int get hashCode =>
      Object.hash(action, button, column, row, shift, alt, ctrl);

  @override
  String toString() => 'Mouse(${action.name} b$button $column,$row)';
}

final class FocusEvent extends InputEvent {
  const FocusEvent({required this.focused});

  final bool focused;

  @override
  bool operator ==(Object other) =>
      other is FocusEvent && other.focused == focused;

  @override
  int get hashCode => focused.hashCode;

  @override
  String toString() => 'Focus($focused)';
}

String _show(String s) {
  final out = StringBuffer();
  for (final r in s.runes) {
    if (r < 0x20 || r == 0x7f) {
      out.write('\\x${r.toRadixString(16).padLeft(2, '0')}');
    } else {
      out.writeCharCode(r);
    }
  }
  return out.toString();
}
