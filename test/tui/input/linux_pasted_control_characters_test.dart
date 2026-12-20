import 'dart:typed_data';

import 'package:kehai/src/tui/terminal/posix_terminal_mode.dart';
import 'package:test/test.dart';

// Linux `termios` flag bits.
const _isig = 0x1, _icanon = 0x2, _echo = 0x8, _iexten = 0x8000;
const _ixon = 0x400, _icrnl = 0x100, _inlcr = 0x40, _igncr = 0x80;

Termios _cooked() {
  final t = Termios(Uint8List(termiosSize));
  t.iflag = _ixon | _icrnl | 0x2000; // IXON, ICRNL, IUTF8
  t.oflag = 0x5; // OPOST | ONLCR
  t.cflag = 0xbf;
  t.lflag = _isig | _icanon | _echo | _iexten | 0x10;
  return t;
}

final class _FakeSettings implements TerminalSettings {
  _FakeSettings(this.current);
  Termios current;
  final writes = <Termios>[];

  @override
  Termios read() => current.copy();

  @override
  void write(Termios settings) {
    writes.add(settings.copy());
    current = settings.copy();
  }
}

void main() {
  group('Linux pasted control characters', () {
    test('Terminal settings restored', () async {
      final original = _cooked();
      final fake = _FakeSettings(original.copy());

      // Normal exit.
      final seen = await withReaderInputMode(fake, () async => fake.current);
      expect(seen.lflag & (_isig | _icanon | _echo | _iexten), 0);
      expect(seen.iflag & (_ixon | _icrnl | _inlcr | _igncr), 0);
      expect(seen.iflag & 0x2000, 0x2000, reason: 'IUTF8 is kept');
      expect(seen.oflag, original.oflag, reason: 'output processing is kept');
      expect(seen.minBytes, 1);
      expect(seen.waitTenths, 0);
      expect(fake.current.bytes, original.bytes);
      expect(fake.writes, hasLength(2));

      // Error exit.
      final fake2 = _FakeSettings(original.copy());
      await expectLater(
        withReaderInputMode<void>(fake2, () async {
          expect(fake2.current.lflag & _isig, 0);
          throw StateError('boom');
        }),
        throwsStateError,
      );
      expect(fake2.current.bytes, original.bytes);
      expect(fake2.writes, hasLength(2));
    });
  });
}
