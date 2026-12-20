import 'package:kehai/src/tui/input/decoder.dart';
import 'package:kehai/src/tui/input/events.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  group('Resize during a paste', () {
    test('Resizes during an oversized paste', () {
      final d = InputDecoder();
      final out = <InputEvent>[...d.add(t('$esc[200~'))];
      final mib = 'r' * (1024 * 1024);
      for (var i = 0; i < 5; i++) {
        out.addAll(d.add(t(mib)));
      }
      for (var i = 0; i < 500; i++) {
        out.addAll(d.add(ResizeToken(i == 499 ? 100 : 60 + i % 7, 30)));
        expect(d.hasDeferredResize, isTrue);
      }
      out.addAll(d.add(t('$esc[201~')));
      expect(out, [
        const PasteTooLargeEvent(InputDecoder.pasteLimitBytes),
        const ResizeEvent(100, 30),
      ]);
      expect(d.hasDeferredResize, isFalse);
    });

    test('Resize while the decoder is stalled', () {
      final out = decode([
        '$esc[200~one',
        const ResizeToken(90, 25),
        const ResizeToken(100, 30),
        '$esc[201~x',
      ]);
      expect(out, [
        const PasteEvent('one'),
        const ResizeEvent(100, 30),
        ch('x'),
      ]);
    });

    test('Resize while the decoder is stalled during a discard', () {
      final d = InputDecoder();
      final out = <InputEvent>[...d.add(t('$esc[200~'))];
      final mib = 's' * (1024 * 1024);
      for (var i = 0; i < 5; i++) {
        out.addAll(d.add(t(mib)));
      }
      out.addAll(
        d.addAll([
          const ResizeToken(90, 25),
          const ResizeToken(100, 30),
          t('$esc[201~x'),
        ]),
      );
      expect(out, [
        const PasteTooLargeEvent(InputDecoder.pasteLimitBytes),
        const ResizeEvent(100, 30),
        ch('x'),
      ]);
    });

    test('a resize outside a paste is emitted at once', () {
      expect(decode([const ResizeToken(50, 10)]), [const ResizeEvent(50, 10)]);
    });

    test('stopping the decoder clears the deferred resize', () {
      final d = decoderWith(['$esc[200~a', const ResizeToken(70, 20)]);
      expect(d.hasDeferredResize, isTrue);
      d.stop();
      expect(d.hasDeferredResize, isFalse);
    });
  });
}
