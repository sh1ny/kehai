import 'package:kehai/src/tui/input/decoder.dart';
import 'package:kehai/src/tui/input/events.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  group('Esc timeout inside a paste', () {
    test('End marker delayed after its ESC', () {
      final out = decode(['$esc[200~text', const EscTimeoutToken(), '[201~']);
      expect(out, [const PasteEvent('text')]);
    });

    test('ESC inside pasted text', () {
      final out = decode([
        '$esc[200~a',
        const EscTimeoutToken(),
        '[31mb',
        '$esc[201~',
      ]);
      expect(out, [const PasteEvent('a$esc[31mb')]);
    });

    test('Recovery after an oversized paste', () {
      final d = InputDecoder();
      final out = <InputEvent>[...d.add(t('$esc[200~'))];
      final chunk = 'y' * (1024 * 1024);
      for (var i = 0; i < 5; i++) {
        out.addAll(d.add(t(chunk)));
      }
      out.addAll(d.add(const EscTimeoutToken()));
      out.addAll(d.add(t('[201~')));
      out.addAll(d.add(t('x')));
      expect(out, [
        const PasteTooLargeEvent(InputDecoder.pasteLimitBytes),
        ch('x'),
      ]);
    });

    group('Literal ESC immediately before the closing marker', () {
      final expected = [const PasteEvent('a$esc'), ch('x')];
      test('together', () {
        expect(decode(['$esc[200~a$esc$esc[201~x']), expected);
      });
      test('split between the two ESC bytes', () {
        expect(decode(['$esc[200~a$esc', '$esc[201~x']), expected);
      });
      test('with an esc-timeout for the first ESC', () {
        expect(
          decode(['$esc[200~a', const EscTimeoutToken(), '$esc[201~x']),
          expected,
        );
      });
    });

    test('Overlapping closing marker during discard', () {
      final d = InputDecoder();
      final out = <InputEvent>[...d.add(t('$esc[200~'))];
      final chunk = 'z' * (1024 * 1024);
      for (var i = 0; i < 5; i++) {
        out.addAll(d.add(t(chunk)));
      }
      out.addAll(d.add(t('$esc$esc[201~x')));
      expect(out, [
        const PasteTooLargeEvent(InputDecoder.pasteLimitBytes),
        ch('x'),
      ]);
    });
  });
}
