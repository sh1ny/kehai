import 'package:kehai/src/tui/input/events.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  group('Key events carry modifiers', () {
    test('Shift+Enter in win32-input-mode', () {
      expect(decode(['$esc[13;28;13;1;16;1_']), [key(Key.enter, shift: true)]);
    });

    test('Shift+Enter in the kitty keyboard protocol', () {
      expect(decode(['$esc[13;2u']), [key(Key.enter, shift: true)]);
    });

    test('Unknown escape sequence', () {
      expect(decode(['$esc[999;9Xa']), [ch('a')]);
    });

    test('Sequence split across reads', () {
      expect(decode(['$esc[13']), isEmpty);
      final d = decoderWith(['$esc[13']);
      expect(d.add(t(';2u')), [key(Key.enter, shift: true)]);
    });

    test('Enter, Ctrl+J and Alt+Enter stay distinct', () {
      expect(decode(['\r']), [key(Key.enter)]);
      expect(decode(['\n']), [ch('j', ctrl: true)]);
      expect(decode(['$esc\r']), [key(Key.enter, alt: true)]);
      expect(decode(['$esc[13;3u']), [key(Key.enter, alt: true)]);
      expect(decode(['$esc[27;2;13~']), [key(Key.enter, shift: true)]);
    });

    test('win32-input-mode Ctrl+C, key release and a bare modifier', () {
      expect(decode([w32(0x43, 3, sc: 46, cs: 8)]), [ch('c', ctrl: true)]);
      expect(decode([w32(0x41, 0x61, sc: 30, kd: 0)]), isEmpty);
      expect(decode([w32(0x10, 0, sc: 42, cs: 16)]), isEmpty);
    });

    test('a character composed through Alt arrives on the Alt release', () {
      expect(decode([w32AltComposed(0x2014)]), [ch('\u2014')]);
      expect(decode([w32AltComposed(0xd83d) + w32AltComposed(0xde00)]), [
        ch('\u{1f600}'),
      ]);
    });

    test('legacy cursor and function keys', () {
      expect(decode(['$esc[A$esc[1;5D${esc}OP$esc[3~$esc[Z']), [
        key(Key.up),
        key(Key.left, ctrl: true),
        key(Key.f1),
        key(Key.delete),
        key(Key.tab, shift: true),
      ]);
    });
  });
}
