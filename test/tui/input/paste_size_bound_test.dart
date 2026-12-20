import 'package:kehai/src/tui/input/decoder.dart';
import 'package:kehai/src/tui/input/events.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  group('Paste size bound', () {
    test('Oversized paste', () {
      final d = InputDecoder();
      final out = <InputEvent>[...d.add(t('$esc[200~'))];
      final mib = 'p' * (1024 * 1024);
      for (var i = 0; i < 5; i++) {
        out.addAll(d.add(t(mib)));
      }
      out.addAll(d.add(t('$esc[201~ok')));
      expect(out, [
        const PasteTooLargeEvent(4 * 1024 * 1024),
        ch('o'),
        ch('k'),
      ]);
    });

    test('Paste at the bound', () {
      final d = InputDecoder();
      final mib = 'q' * (1024 * 1024);
      final out = <InputEvent>[...d.add(t('$esc[200~'))];
      for (var i = 0; i < 4; i++) {
        out.addAll(d.add(t(mib)));
      }
      out.addAll(d.add(t('$esc[201~')));
      expect(out, hasLength(1));
      expect(
        (out.single as PasteEvent).text.length,
        InputDecoder.pasteLimitBytes,
      );
    });
  });
}
