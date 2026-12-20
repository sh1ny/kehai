import 'dart:convert';

import 'package:kehai/src/tui/input/decoder.dart';
import 'package:kehai/src/tui/input/events.dart';

const esc = '\x1b';

/// UTF-8 bytes of [s].
List<int> b(String s) => utf8.encode(s);

/// One byte token holding [s].
BytesToken t(String s, {int ms = 0, bool stall = false}) => BytesToken.of(
  b(s),
  time: Duration(milliseconds: ms),
  afterStall: stall,
);

/// Decodes each string as its own read.
List<InputEvent> decode(List<Object> parts, {InputDecoder? decoder}) {
  final d = decoder ?? InputDecoder();
  final out = <InputEvent>[];
  for (final p in parts) {
    out.addAll(d.add(p is String ? t(p) : p as InputToken));
  }
  return out;
}

KeyEvent ch(String c, {bool alt = false, bool ctrl = false, int ms = 0}) =>
    KeyEvent(
      Key.char,
      char: c,
      alt: alt,
      ctrl: ctrl,
      time: Duration(milliseconds: ms),
    );

KeyEvent key(
  Key k, {
  bool shift = false,
  bool alt = false,
  bool ctrl = false,
  int ms = 0,
  bool stall = false,
}) => KeyEvent(
  k,
  shift: shift,
  alt: alt,
  ctrl: ctrl,
  time: Duration(milliseconds: ms),
  afterStall: stall,
);

/// Typed characters of [s] as key events.
List<KeyEvent> typed(String s, {int ms = 0}) => [
  for (final r in s.runes)
    r == 0x0d ? key(Key.enter, ms: ms) : ch(String.fromCharCode(r), ms: ms),
];

/// A win32-input-mode key-down sequence for [char] with no modifiers.
String w32(int vk, int uc, {int sc = 0, int cs = 0, int kd = 1, int rc = 1}) =>
    '$esc[$vk;$sc;$uc;$kd;$cs;${rc}_';

/// [s] as win32-input-mode key-down sequences, one per UTF-16 unit.
String w32Text(String s) => s.codeUnits.map((u) => w32(0, u)).join();

/// [unit] as conhost sends a character that is not on the keyboard layout:
/// an Alt press with no character, then the Alt release carrying it.
String w32AltComposed(int unit) =>
    w32(0x12, 0, sc: 56, cs: 2) + w32(0x12, unit, sc: 56, kd: 0);

bool isKey(InputEvent e, Key k) => e is KeyEvent && e.key == k;

/// A decoder that has already decoded [parts].
InputDecoder decoderWith(List<Object> parts) {
  final d = InputDecoder();
  decode(parts, decoder: d);
  return d;
}
