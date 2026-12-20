import 'dart:convert';
import 'dart:typed_data';

import 'events.dart';

/// Decodes the reader's token stream into key, paste, mouse, focus and resize
/// events.
///
/// It has no timer: a trailing ESC waits for the reader's next token, which
/// is either the bytes acquired after it or an `esc-timeout` token standing
/// for the ESC itself.
///
/// Decoding runs in two layers. The outer layer recognises win32-input-mode
/// key sequences (`ESC [ Vk ; Sc ; Uc ; Kd ; Cs ; Rc _`) and turns the
/// characters they carry back into the stream, so paste markers sent as
/// characters inside such sequences decode like raw ones. Every other byte
/// passes to the inner layer, which decodes VT input: legacy keys, the kitty
/// keyboard protocol, modifyOtherKeys, bracketed paste, SGR mouse and focus
/// reports.
final class InputDecoder {
  /// The most text one paste may hold.
  static const pasteLimitBytes = 4 * 1024 * 1024;

  /// The most bytes of one escape sequence the decoder retains.
  static const sequenceLimitBytes = 64;

  // The longest win32-input-mode sequence held while it is recognised:
  // ESC, `[`, six numbers of up to five digits and five separators.
  static const _win32Limit = 40;

  var _out = <InputEvent>[];

  // Outer layer: a possible win32-input-mode sequence, starting with ESC.
  final _outer = <int>[];
  var _outerTime = Duration.zero;
  var _outerStall = false;
  // After a too-long candidate was handed to the inner layer, the rest of
  // that sequence passes through until its final byte.
  var _passthrough = false;
  int? _highSurrogate;

  // Inner layer.
  var _state = _State.ground;
  final _seq = <int>[];
  var _seqOverflow = false;
  var _seqTime = Duration.zero;
  var _seqStall = false;

  // A UTF-8 character in progress outside a paste.
  final _utf8 = <int>[];
  var _utf8Need = 0;
  var _utf8Alt = false;
  var _utf8Time = Duration.zero;
  var _utf8Stall = false;

  // Paste.
  var _inPaste = false;
  var _discarding = false;
  var _paste = BytesBuilder(copy: false);
  var _pasteLength = 0;
  var _markerMatched = 0;
  var _lastWasCr = false;
  ResizeEvent? _deferredResize;

  static const _closingMarker = [0x1b, 0x5b, 0x32, 0x30, 0x31, 0x7e];

  /// Decodes one token and returns the events it completes, in order.
  List<InputEvent> add(InputToken token) {
    _out = <InputEvent>[];
    switch (token) {
      case BytesToken(:final segments):
        for (final segment in segments) {
          _segment(segment);
        }
      case EscTimeoutToken(:final time, :final afterStall):
        _escTimeout(time, afterStall);
      case ResizeToken(:final columns, :final rows):
        final resize = ResizeEvent(columns, rows);
        if (_inPaste) {
          _deferredResize = resize;
        } else {
          _out.add(resize);
        }
    }
    return _out;
  }

  /// Decodes every token in order.
  List<InputEvent> addAll(Iterable<InputToken> tokens) => [
    for (final token in tokens) ...add(token),
  ];

  /// Bytes of an unfinished escape sequence currently retained.
  int get retainedSequenceBytes {
    var inner = 0;
    if (_state == _State.csi) inner = _seqOverflow ? 2 : 2 + _seq.length;
    if (_state == _State.escape || _state == _State.ss3) inner = 2;
    return inner > _outer.length ? inner : _outer.length;
  }

  /// Whether a resize is deferred until the current paste ends.
  bool get hasDeferredResize => _deferredResize != null;

  /// Stops decoding and clears the deferred resize.
  void stop() {
    _deferredResize = null;
  }

  void _segment(Segment segment) {
    final bytes = segment.bytes;
    var i = 0;
    while (i < bytes.length) {
      // Fast path for paste text: copy runs of ordinary bytes at once.
      if (_inPaste && _outer.isEmpty && !_passthrough && _markerMatched == 0) {
        var j = i;
        while (j < bytes.length) {
          final b = bytes[j];
          if (b == 0x1b || b == 0x0d || b == 0x0a) break;
          j++;
        }
        if (j > i) {
          _pasteAppendRun(bytes, i, j);
          _lastWasCr = false;
          i = j;
          continue;
        }
      }
      _outerByte(bytes[i], segment.time, segment.afterStall);
      i++;
    }
  }

  // ---------------------------------------------------------------- outer

  void _outerByte(int b, Duration time, bool stall) {
    if (_passthrough) {
      if (b == 0x1b || b < 0x20 || b >= 0x40) _passthrough = false;
      if (b != 0x1b) {
        _innerByte(b, time, stall);
        return;
      }
    }
    if (_outer.isEmpty) {
      if (b == 0x1b) {
        _outer.add(b);
        _outerTime = time;
        _outerStall = stall;
      } else {
        _innerByte(b, time, stall);
      }
      return;
    }
    if (_outer.length == 1) {
      if (b == 0x5b) {
        _outer.add(b);
      } else {
        _flushOuter();
        _outerByte(b, time, stall);
      }
      return;
    }
    if ((b >= 0x30 && b <= 0x39) || b == 0x3b) {
      _outer.add(b);
      if (_outer.length > _win32Limit) {
        _flushOuter();
        _passthrough = true;
      }
      return;
    }
    if (b == 0x5f) {
      final params = String.fromCharCodes(_outer, 2);
      final time0 = _outerTime;
      final stall0 = _outerStall;
      _outer.clear();
      _win32(params, time0, stall0);
      return;
    }
    _flushOuter();
    _outerByte(b, time, stall);
  }

  /// Hands a held candidate that is not a win32-input-mode sequence to the
  /// inner layer.
  void _flushOuter() {
    final held = List<int>.of(_outer);
    _outer.clear();
    for (final b in held) {
      _innerByte(b, _outerTime, _outerStall);
    }
  }

  void _escTimeout(Duration time, bool stall) {
    if (_outer.isNotEmpty) _flushOuter();
    _passthrough = false;
    if (_inPaste) {
      _pasteByte(0x1b);
      return;
    }
    _flushUtf8();
    // A timed-out ESC abandons any unfinished sequence, then stands alone.
    _state = _State.ground;
    _seq.clear();
    _emitKey(Key.escape, time: time, stall: stall);
  }

  void _win32(String params, Duration time, bool stall) {
    final parts = params.split(';');
    int at(int i, int fallback) =>
        i < parts.length ? int.tryParse(parts[i]) ?? fallback : fallback;
    final vk = at(0, 0);
    final sc = at(1, 0);
    var uc = at(2, 0);
    final keyDown = at(3, 0);
    var cs = at(4, 0);
    var repeat = at(5, 1);
    if (keyDown == 0) {
      // conhost delivers a character that is not on the keyboard layout
      // (pasted or typed with Alt and the numeric keypad) on the release
      // of Alt; every other release is dropped.
      if (vk != _vkMenu || uc == 0) return;
      cs = 0;
      repeat = 1;
    }
    if (repeat < 1) repeat = 1;
    if (repeat > 256) repeat = 256;

    final shift = cs & 0x10 != 0;
    final ctrl = cs & 0x0c != 0;
    final rightAlt = cs & 0x01 != 0;
    final alt = cs & 0x03 != 0;

    if (uc == 0) {
      if (_inPaste) return;
      final special = _win32Special(vk);
      if (special != null) {
        for (var r = 0; r < repeat; r++) {
          _emitKey(
            special,
            shift: shift,
            alt: alt,
            ctrl: ctrl,
            time: time,
            stall: stall,
          );
        }
      } else if (vk == 0x20 && ctrl) {
        _emitKey(
          Key.char,
          char: ' ',
          ctrl: true,
          alt: alt,
          time: time,
          stall: stall,
        );
      }
      return;
    }

    if (uc >= 0xd800 && uc <= 0xdbff) {
      _highSurrogate = uc;
      return;
    }
    if (uc >= 0xdc00 && uc <= 0xdfff) {
      final high = _highSurrogate;
      _highSurrogate = null;
      if (high == null) return;
      uc = 0x10000 + ((high - 0xd800) << 10) + (uc - 0xdc00);
    } else {
      _highSurrogate = null;
    }

    final pending = _inPaste || _state != _State.ground || _utf8Need > 0;
    for (var r = 0; r < repeat; r++) {
      if (pending || (vk == 0 && uc == 0x1b) || (uc == 0x1b && sc == 0)) {
        // Characters inside a paste or an unfinished sequence, and
        // synthesized ESC characters (a marker's first byte), rejoin the
        // byte stream.
        _inject(uc, time, stall);
        continue;
      }
      if (vk == 0x0d || uc == 0x0d) {
        _emitKey(
          Key.enter,
          shift: shift,
          alt: alt,
          ctrl: ctrl,
          time: time,
          stall: stall,
        );
      } else if (vk == 0x09 || uc == 0x09) {
        _emitKey(
          Key.tab,
          shift: shift,
          alt: alt,
          ctrl: ctrl,
          time: time,
          stall: stall,
        );
      } else if (vk == 0x08 || uc == 0x08 || uc == 0x7f) {
        _emitKey(
          Key.backspace,
          shift: shift,
          alt: alt,
          ctrl: ctrl,
          time: time,
          stall: stall,
        );
      } else if (uc == 0x1b) {
        _emitKey(
          Key.escape,
          shift: shift,
          alt: alt,
          ctrl: ctrl,
          time: time,
          stall: stall,
        );
      } else if (uc < 0x20) {
        _emitKey(
          Key.char,
          char: _ctrlChar(uc),
          ctrl: true,
          alt: alt,
          time: time,
          stall: stall,
        );
      } else {
        // AltGr (right Alt with Ctrl) produces a plain character.
        final altGr = rightAlt && ctrl;
        _emitKey(
          Key.char,
          char: String.fromCharCode(uc),
          alt: alt && !altGr,
          time: time,
          stall: stall,
        );
      }
    }
  }

  void _inject(int codePoint, Duration time, bool stall) {
    for (final b in utf8.encode(String.fromCharCode(codePoint))) {
      if (_inPaste) {
        _pasteByte(b);
      } else {
        _innerByte(b, time, stall);
      }
    }
  }

  // Windows' virtual-key code for Alt.
  static const _vkMenu = 0x12;

  static Key? _win32Special(int vk) => switch (vk) {
    0x25 => Key.left,
    0x26 => Key.up,
    0x27 => Key.right,
    0x28 => Key.down,
    0x21 => Key.pageUp,
    0x22 => Key.pageDown,
    0x23 => Key.end,
    0x24 => Key.home,
    0x2d => Key.insert,
    0x2e => Key.delete,
    >= 0x70 && <= 0x7b => Key.values[Key.f1.index + vk - 0x70],
    _ => null,
  };

  // ---------------------------------------------------------------- inner

  void _innerByte(int b, Duration time, bool stall) {
    if (_inPaste) {
      _pasteByte(b);
      return;
    }
    switch (_state) {
      case _State.ground:
        _ground(b, time, stall);
      case _State.escape:
        _escape(b, time, stall);
      case _State.csi:
        _csiByte(b, time, stall);
      case _State.ss3:
        _ss3Byte(b, time, stall);
    }
  }

  void _ground(int b, Duration time, bool stall) {
    if (_utf8Need > 0) {
      if (b >= 0x80 && b <= 0xbf) {
        _utf8.add(b);
        if (--_utf8Need == 0) {
          final text = utf8.decode(_utf8, allowMalformed: true);
          _utf8.clear();
          _emitKey(
            Key.char,
            char: text,
            alt: _utf8Alt,
            time: _utf8Time,
            stall: _utf8Stall,
          );
        }
        return;
      }
      _flushUtf8();
    }
    if (b == 0x1b) {
      _state = _State.escape;
      _seqTime = time;
      _seqStall = stall;
      return;
    }
    if (b >= 0x80) {
      _startUtf8(b, alt: false, time: time, stall: stall);
      return;
    }
    _plainByte(b, alt: false, time: time, stall: stall);
  }

  void _plainByte(
    int b, {
    required bool alt,
    required Duration time,
    required bool stall,
  }) {
    switch (b) {
      case 0x0d:
        _emitKey(Key.enter, alt: alt, time: time, stall: stall);
      case 0x09:
        _emitKey(Key.tab, alt: alt, time: time, stall: stall);
      case 0x7f:
        _emitKey(Key.backspace, alt: alt, time: time, stall: stall);
      case 0x08:
        _emitKey(Key.backspace, ctrl: true, alt: alt, time: time, stall: stall);
      case 0x00:
        _emitKey(
          Key.char,
          char: ' ',
          ctrl: true,
          alt: alt,
          time: time,
          stall: stall,
        );
      case < 0x20:
        _emitKey(
          Key.char,
          char: _ctrlChar(b),
          ctrl: true,
          alt: alt,
          time: time,
          stall: stall,
        );
      default:
        _emitKey(
          Key.char,
          char: String.fromCharCode(b),
          alt: alt,
          time: time,
          stall: stall,
        );
    }
  }

  static String _ctrlChar(int c) => c >= 0x01 && c <= 0x1a
      ? String.fromCharCode(0x60 + c)
      : String.fromCharCode(0x40 + c);

  void _startUtf8(
    int lead, {
    required bool alt,
    required Duration time,
    required bool stall,
  }) {
    final need = switch (lead) {
      >= 0xc2 && <= 0xdf => 1,
      >= 0xe0 && <= 0xef => 2,
      >= 0xf0 && <= 0xf4 => 3,
      _ => 0,
    };
    if (need == 0) {
      _emitKey(Key.char, char: '\u{FFFD}', alt: alt, time: time, stall: stall);
      return;
    }
    _utf8
      ..clear()
      ..add(lead);
    _utf8Need = need;
    _utf8Alt = alt;
    _utf8Time = time;
    _utf8Stall = stall;
  }

  void _flushUtf8() {
    if (_utf8Need == 0) return;
    _utf8.clear();
    _utf8Need = 0;
    _emitKey(
      Key.char,
      char: '\u{FFFD}',
      alt: _utf8Alt,
      time: _utf8Time,
      stall: _utf8Stall,
    );
  }

  void _escape(int b, Duration time, bool stall) {
    switch (b) {
      case 0x5b:
        _state = _State.csi;
        _seq.clear();
        _seqOverflow = false;
      case 0x4f:
        _state = _State.ss3;
      case 0x1b:
        _emitKey(Key.escape, time: _seqTime, stall: _seqStall);
        _seqTime = time;
        _seqStall = stall;
      case 0x0d || 0x7f || 0x08:
        _state = _State.ground;
        _plainByte(b, alt: true, time: _seqTime, stall: _seqStall);
      case < 0x20:
        _state = _State.ground;
        _emitKey(Key.escape, time: _seqTime, stall: _seqStall);
        _ground(b, time, stall);
      case >= 0x80:
        _state = _State.ground;
        _startUtf8(b, alt: true, time: _seqTime, stall: _seqStall);
      default:
        _state = _State.ground;
        _plainByte(b, alt: true, time: _seqTime, stall: _seqStall);
    }
  }

  void _csiByte(int b, Duration time, bool stall) {
    if (b == 0x1b) {
      // A fresh ESC abandons the unfinished sequence.
      _seq.clear();
      _state = _State.escape;
      _seqTime = time;
      _seqStall = stall;
      return;
    }
    if (b >= 0x20 && b <= 0x3f) {
      if (_seqOverflow) return;
      if (_seq.length + 2 >= sequenceLimitBytes) {
        _seqOverflow = true;
        _seq.clear();
        return;
      }
      _seq.add(b);
      return;
    }
    if (b >= 0x40 && b <= 0x7e) {
      _state = _State.ground;
      if (_seqOverflow) {
        _seqOverflow = false;
        return;
      }
      final params = String.fromCharCodes(_seq);
      _seq.clear();
      _dispatchCsi(params, b);
      return;
    }
    // Any other byte abandons the sequence and decodes on its own.
    _seq.clear();
    _seqOverflow = false;
    _state = _State.ground;
    _ground(b, time, stall);
  }

  void _ss3Byte(int b, Duration time, bool stall) {
    if (b == 0x1b) {
      _state = _State.escape;
      _seqTime = time;
      _seqStall = stall;
      return;
    }
    if (b >= 0x40 && b <= 0x7e) {
      _state = _State.ground;
      final k = _finalKey(b);
      if (k != null) _emitKey(k, time: _seqTime, stall: _seqStall);
      return;
    }
    _state = _State.ground;
    _ground(b, time, stall);
  }

  static Key? _finalKey(int f) => switch (f) {
    0x41 => Key.up,
    0x42 => Key.down,
    0x43 => Key.right,
    0x44 => Key.left,
    0x48 => Key.home,
    0x46 => Key.end,
    0x50 => Key.f1,
    0x51 => Key.f2,
    0x52 => Key.f3,
    0x53 => Key.f4,
    _ => null,
  };

  void _dispatchCsi(String params, int finalByte) {
    final time = _seqTime;
    final stall = _seqStall;
    if (params.startsWith('<') && (finalByte == 0x4d || finalByte == 0x6d)) {
      _mouse(params.substring(1), pressed: finalByte == 0x4d);
      return;
    }
    if (params.isNotEmpty && '?>='.contains(params[0])) return;
    final fields = params.isEmpty ? <String>[] : params.split(';');
    int field(int i, int sub, int fallback) {
      if (i >= fields.length) return fallback;
      final subs = fields[i].split(':');
      if (sub >= subs.length || subs[sub].isEmpty) return fallback;
      return int.tryParse(subs[sub]) ?? fallback;
    }

    final mods = field(1, 0, 1) - 1;
    final shift = mods & 1 != 0;
    final alt = mods & 2 != 0;
    final ctrl = mods & 4 != 0;

    switch (finalByte) {
      case 0x7e: // ~
        final n = field(0, 0, 0);
        if (n == 200) {
          _openPaste();
          return;
        }
        if (n == 201) return;
        if (n == 27) {
          _codeKey(field(2, 0, 0), field(1, 0, 1) - 1, time, stall);
          return;
        }
        final k = switch (n) {
          2 => Key.insert,
          3 => Key.delete,
          5 => Key.pageUp,
          6 => Key.pageDown,
          1 || 7 => Key.home,
          4 || 8 => Key.end,
          11 => Key.f1,
          12 => Key.f2,
          13 => Key.f3,
          14 => Key.f4,
          15 => Key.f5,
          17 => Key.f6,
          18 => Key.f7,
          19 => Key.f8,
          20 => Key.f9,
          21 => Key.f10,
          23 => Key.f11,
          24 => Key.f12,
          _ => null,
        };
        if (k != null) {
          _emitKey(
            k,
            shift: shift,
            alt: alt,
            ctrl: ctrl,
            time: time,
            stall: stall,
          );
        }
      case 0x75: // u, the kitty keyboard protocol
        if (field(1, 1, 1) == 3) return; // key release
        _codeKey(field(0, 0, 0), mods, time, stall);
      case 0x5a: // Z
        _emitKey(Key.tab, shift: true, time: time, stall: stall);
      case 0x49 when params.isEmpty: // I
        _out.add(const FocusEvent(focused: true));
      case 0x4f when params.isEmpty: // O
        _out.add(const FocusEvent(focused: false));
      default:
        final k = _finalKey(finalByte);
        if (k != null) {
          _emitKey(
            k,
            shift: shift,
            alt: alt,
            ctrl: ctrl,
            time: time,
            stall: stall,
          );
        }
    }
  }

  void _codeKey(int code, int mods, Duration time, bool stall) {
    final shift = mods & 1 != 0;
    final alt = mods & 2 != 0;
    final ctrl = mods & 4 != 0;
    final k = switch (code) {
      13 => Key.enter,
      9 => Key.tab,
      127 || 8 => Key.backspace,
      27 => Key.escape,
      _ => Key.char,
    };
    if (k != Key.char) {
      _emitKey(k, shift: shift, alt: alt, ctrl: ctrl, time: time, stall: stall);
      return;
    }
    if (code < 0x20 || code > 0x10ffff || (code >= 0xd800 && code <= 0xdfff)) {
      return;
    }
    var char = String.fromCharCode(code);
    if (ctrl) char = char.toLowerCase();
    _emitKey(
      Key.char,
      char: char,
      shift: shift,
      alt: alt,
      ctrl: ctrl,
      time: time,
      stall: stall,
    );
  }

  void _mouse(String params, {required bool pressed}) {
    final parts = params.split(';');
    if (parts.length != 3) return;
    final code = int.tryParse(parts[0]);
    final column = int.tryParse(parts[1]);
    final row = int.tryParse(parts[2]);
    if (code == null || column == null || row == null) return;
    final shift = code & 4 != 0;
    final alt = code & 8 != 0;
    final ctrl = code & 16 != 0;
    final MouseAction action;
    if (code & 64 != 0) {
      action = code & 1 == 0 ? MouseAction.wheelUp : MouseAction.wheelDown;
    } else if (code & 32 != 0) {
      action = MouseAction.move;
    } else {
      action = pressed ? MouseAction.press : MouseAction.release;
    }
    _out.add(
      MouseEvent(
        action,
        button: code & 3,
        column: column,
        row: row,
        shift: shift,
        alt: alt,
        ctrl: ctrl,
      ),
    );
  }

  // ---------------------------------------------------------------- paste

  void _openPaste() {
    _inPaste = true;
    _discarding = false;
    _paste = BytesBuilder(copy: false);
    _pasteLength = 0;
    _markerMatched = 0;
    _lastWasCr = false;
  }

  void _pasteByte(int b) {
    if (b == _closingMarker[_markerMatched]) {
      _markerMatched++;
      if (_markerMatched == _closingMarker.length) _closePaste();
      return;
    }
    // The candidate failed. Its bytes are text, except an ESC, which can
    // begin another closing marker and is kept.
    if (_markerMatched > 0) {
      for (var i = 0; i < _markerMatched; i++) {
        _pasteText(_closingMarker[i]);
      }
      _markerMatched = 0;
    }
    if (b == 0x1b) {
      _markerMatched = 1;
      return;
    }
    _pasteText(b);
  }

  void _pasteText(int b) {
    if (b == 0x0d) {
      _pasteAppend(0x0a);
      _lastWasCr = true;
      return;
    }
    if (b == 0x0a && _lastWasCr) {
      _lastWasCr = false;
      return;
    }
    _lastWasCr = false;
    _pasteAppend(b);
  }

  void _pasteAppend(int b) {
    if (_discarding) return;
    if (_pasteLength + 1 > pasteLimitBytes) {
      _startDiscard();
      return;
    }
    _paste.addByte(b);
    _pasteLength++;
  }

  void _pasteAppendRun(List<int> bytes, int start, int end) {
    if (_discarding) return;
    final n = end - start;
    if (_pasteLength + n > pasteLimitBytes) {
      _startDiscard();
      return;
    }
    _paste.add(
      bytes is Uint8List
          ? Uint8List.sublistView(bytes, start, end)
          : bytes.sublist(start, end),
    );
    _pasteLength += n;
  }

  void _startDiscard() {
    _discarding = true;
    _paste = BytesBuilder(copy: false);
    _pasteLength = 0;
  }

  void _closePaste() {
    _inPaste = false;
    _markerMatched = 0;
    _lastWasCr = false;
    if (_discarding) {
      _discarding = false;
      _out.add(const PasteTooLargeEvent(pasteLimitBytes));
    } else {
      _out.add(
        PasteEvent(utf8.decode(_paste.takeBytes(), allowMalformed: true)),
      );
    }
    _paste = BytesBuilder(copy: false);
    _pasteLength = 0;
    _state = _State.ground;
    final deferred = _deferredResize;
    if (deferred != null) {
      _deferredResize = null;
      _out.add(deferred);
    }
  }

  // ----------------------------------------------------------------- emit

  void _emitKey(
    Key key, {
    String? char,
    bool shift = false,
    bool alt = false,
    bool ctrl = false,
    required Duration time,
    required bool stall,
  }) {
    _out.add(
      KeyEvent(
        key,
        char: char,
        shift: shift,
        alt: alt,
        ctrl: ctrl,
        time: time,
        afterStall: stall,
      ),
    );
  }
}

enum _State { ground, escape, csi, ss3 }
