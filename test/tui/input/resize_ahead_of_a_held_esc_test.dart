import 'package:kehai/src/tui/input/decoder.dart';
import 'package:kehai/src/tui/input/events.dart';
import 'package:test/test.dart';

import 'fake_port.dart';
import 'support.dart';

void main() {
  group('Resize ahead of a held Esc', () {
    test('Resize between a held Esc and its paste marker', () {
      final port = FakePort(
        windows: false,
        arrivals: [
          Arrival.text(0, esc),
          Arrival.resize(10, 50, 10),
          Arrival.text(20, '[200~one\r\ntwo$esc[201~'),
        ],
      );
      runReader(port);
      expect(InputDecoder().addAll(port.tokens), [
        const ResizeEvent(50, 10),
        const PasteEvent('one\ntwo'),
      ]);
    });

    test('Resize between a held Esc and its timeout', () {
      final port = FakePort(
        windows: false,
        arrivals: [Arrival.text(0, esc), Arrival.resize(10, 50, 10)],
      );
      runReader(port);
      expect(port.sent.map((s) => s.$1), [
        const Duration(milliseconds: 10),
        const Duration(milliseconds: 50),
      ]);
      expect(port.sent[0].$2.single, isA<ResizeToken>());
      final timeout = port.sent[1].$2.single as EscTimeoutToken;
      expect(timeout.time, Duration.zero);
      expect(InputDecoder().addAll(port.tokens), [
        const ResizeEvent(50, 10),
        key(Key.escape),
      ]);
    });

    test('Resizes while an Esc is held and credit is exhausted', () {
      final port = FakePort(
        windows: false,
        autoAck: false,
        ackTimesMs: [100],
        arrivals: [
          Arrival.text(0, 'a'),
          Arrival.text(1, 'b'),
          Arrival.text(2, 'c'),
          Arrival.text(3, 'd$esc'),
          Arrival.resize(10, 80, 24),
          Arrival.resize(20, 60, 20),
          Arrival.resize(30, 50, 10),
          Arrival.text(40, '[200~p$esc[201~'),
        ],
      );
      final core = runReader(port);
      expect(port.maxWakeBytes, lessThanOrEqualTo(1));
      expect(port.tokens.whereType<ResizeToken>(), hasLength(1));
      expect(core.holdsResize, isFalse);
      final events = InputDecoder().addAll(port.tokens);
      expect(
        events.whereType<KeyEvent>().where((k) => k.key == Key.escape),
        isEmpty,
      );
      expect(events.sublist(4), [
        const ResizeEvent(50, 10),
        const PasteEvent('p'),
      ]);
    });
  });
}
