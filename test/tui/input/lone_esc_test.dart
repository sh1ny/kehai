import 'package:kehai/src/tui/input/decoder.dart';
import 'package:kehai/src/tui/input/events.dart';
import 'package:test/test.dart';

import 'fake_port.dart';
import 'support.dart';

List<InputEvent> decodeSent(FakePort port) =>
    InputDecoder().addAll(port.tokens);

void main() {
  group('Lone Esc', () {
    test('Lone Esc', () {
      final port = FakePort(windows: false, arrivals: [Arrival.text(0, esc)]);
      runReader(port);
      expect(port.sent, hasLength(1));
      final (at, batch) = port.sent.single;
      expect(at, const Duration(milliseconds: 50));
      expect(batch.single, isA<EscTimeoutToken>());
      expect(decodeSent(port), [key(Key.escape)]);
      // None before the timeout: the decoder emits nothing for a bare ESC.
      expect(InputDecoder().add(t(esc)), isEmpty);
    });

    test('Paste split immediately after CSI introducer', () {
      final out = decode(['$esc[', '200~a\rb$esc[201~']);
      expect(out, [const PasteEvent('a\nb')]);
    });

    test('Modified key split immediately after CSI introducer', () {
      expect(decode(['$esc[', '13;2u']), [key(Key.enter, shift: true)]);
    });

    test('Alt+M across reads', () {
      final port = FakePort(
        windows: false,
        arrivals: [Arrival.text(0, esc), Arrival.text(30, 'm')],
      );
      runReader(port);
      expect(port.tokens.whereType<EscTimeoutToken>(), isEmpty);
      expect(decodeSent(port), [ch('m', alt: true)]);
    });

    test('Client stalled while a paste starts', () {
      // The client acknowledges nothing for 200 ms; the reader still has
      // credit, so it sends the ESC with its continuation.
      final port = FakePort(
        windows: false,
        autoAck: false,
        ackTimesMs: [200, 200, 200, 200],
        arrivals: [
          Arrival.text(0, esc),
          Arrival.text(20, '[200~a\rb'),
          Arrival.text(300, '$esc[201~'),
        ],
      );
      runReader(port);
      expect(port.tokens.whereType<EscTimeoutToken>(), isEmpty);
      final out = decodeSent(port);
      expect(out, [const PasteEvent('a\nb')]);
    });

    test('Marker delivered late by the terminal', () {
      final port = FakePort(
        windows: false,
        arrivals: [Arrival.text(0, esc), Arrival.text(80, '[200~a')],
      );
      runReader(port);
      expect(decodeSent(port), [key(Key.escape), ...typed('[200~a', ms: 80)]);
    });

    test(
      'ESC then a byte that cannot continue a sequence emits Esc at once',
      () {
        expect(decode(['$esc\x01']), [key(Key.escape), ch('a', ctrl: true)]);
      },
    );

    test('kitty unambiguous Esc report needs no wait', () {
      expect(decode(['$esc[27u']), [key(Key.escape)]);
    });
  });
}
