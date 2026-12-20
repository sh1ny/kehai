import 'package:kehai/src/tui/input/decoder.dart';
import 'package:kehai/src/tui/input/events.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  group('Oversized escape sequence recovery', () {
    test('Oversized unknown CSI', () {
      final digits = '1' * 80;
      expect(decode(['$esc[${digits}za']), [ch('a')]);
      // Split across the overflow boundary.
      for (final cut in [60, 63, 64, 65, 66, 70]) {
        final d = InputDecoder();
        final whole = '$esc[${digits}za';
        final out = [
          ...d.add(t(whole.substring(0, cut))),
          ...d.add(t(whole.substring(cut))),
        ];
        expect(out, [ch('a')], reason: 'cut at $cut');
        expect(d.retainedSequenceBytes, lessThanOrEqualTo(64));
      }
    });

    test('Paste after an unterminated oversized CSI', () {
      final out = decode(['$esc[${'7' * 80}$esc[200~a\rb$esc[201~']);
      expect(out, [const PasteEvent('a\nb')]);
    });

    test('Paste after an incomplete SS3 prefix', () {
      final out = decode(['${esc}O', '$esc[200~a\r b$esc[201~']);
      expect(out, [const PasteEvent('a\n b')]);
    });

    test('Sustained oversized CSI', () {
      final d = InputDecoder();
      expect(d.add(t('$esc[')), isEmpty);
      final chunk = '9' * 4096;
      var maxRetained = 0;
      for (var i = 0; i < 256; i++) {
        expect(d.add(t(chunk)), isEmpty);
        if (d.retainedSequenceBytes > maxRetained) {
          maxRetained = d.retainedSequenceBytes;
        }
      }
      expect(maxRetained, lessThanOrEqualTo(InputDecoder.sequenceLimitBytes));
      expect(d.add(t('ma')), [ch('a')]);
    });
  });
}
