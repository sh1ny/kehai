import 'package:kehai/src/tui/input/decoder.dart';
import 'package:kehai/src/tui/input/events.dart';
import 'package:test/test.dart';

import 'fake_port.dart';
import 'support.dart';

void main() {
  group('Reader times a trailing Esc', () {
    test('Reader timeout token', () {
      final port = FakePort(
        windows: false,
        arrivals: [Arrival.text(0, 'ab$esc')],
      );
      runReader(port);
      expect(port.sent, hasLength(2));
      final (at0, first) = port.sent[0];
      expect(at0, Duration.zero);
      expect((first.single as BytesToken).segments.single.bytes, b('ab'));
      final (at1, second) = port.sent[1];
      expect(at1, const Duration(milliseconds: 50));
      expect((second.single as EscTimeoutToken).time, Duration.zero);

      // More bytes acquired first: no timeout.
      final port2 = FakePort(
        windows: false,
        arrivals: [Arrival.text(0, 'ab$esc'), Arrival.text(20, 'x')],
      );
      runReader(port2);
      expect(port2.tokens.whereType<EscTimeoutToken>(), isEmpty);
      final last = port2.sent.last.$2.single as BytesToken;
      expect(last.segments.map((s) => s.bytes), [b(esc), b('x')]);
    });

    test('Handoff full while a paste starts', () {
      final port = FakePort(
        windows: false,
        autoAck: false,
        ackTimesMs: [230],
        arrivals: [
          Arrival.text(0, 'a'),
          Arrival.text(10, 'b'),
          Arrival.text(20, 'c'),
          Arrival.text(30, 'd$esc'),
          Arrival.text(35, '[200~hi\r\nyo$esc[201~'),
        ],
      );
      runReader(port);
      expect(port.tokens.whereType<EscTimeoutToken>(), isEmpty);
      expect(port.sent, hasLength(5));
      final (at, fifth) = port.sent[4];
      expect(at, const Duration(milliseconds: 230));
      final segments = (fifth.first as BytesToken).segments;
      expect(segments.first.bytes, b(esc));
      expect(String.fromCharCodes(segments[1].bytes), startsWith('[200~'));
      expect(InputDecoder().addAll(port.tokens), [
        ch('a'),
        ch('b', ms: 10),
        ch('c', ms: 20),
        ch('d', ms: 30),
        const PasteEvent('hi\nyo'),
      ]);
    });
  });
}
