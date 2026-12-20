import 'package:kehai/src/tui/input/decoder.dart';
import 'package:kehai/src/tui/input/events.dart';
import 'package:test/test.dart';

import 'fake_port.dart';
import 'support.dart';

void main() {
  group('Windows resize run closes on an empty queue', () {
    test('Windows resize without keyboard input', () {
      // The resize reaches the decoder with no key, resize or shutdown
      // after it; the client draws the minimum-window warning from it
      // (checked with the layout in the client tests).
      final port = FakePort(
        windows: true,
        arrivals: [Arrival.resize(10, 50, 10)],
      );
      runReader(port);
      expect(port.sent, hasLength(1));
      expect(port.sent.single.$1, const Duration(milliseconds: 10));
      expect(InputDecoder().addAll(port.tokens), [const ResizeEvent(50, 10)]);
    });

    test('Windows trailing resize run across populated reads', () {
      final port = FakePort(
        windows: true,
        recordsPerRead: 3,
        arrivals: [
          Arrival.text(0, 'ab'),
          Arrival.resize(0, 80, 24),
          Arrival.resize(0, 60, 20),
          Arrival.resize(0, 50, 10),
        ],
      );
      runReader(port);
      expect(port.reads.map((r) => r.$2), [3, 2]);
      final events = InputDecoder().addAll(port.tokens);
      expect(events, [ch('a'), ch('b'), const ResizeEvent(50, 10)]);
    });

    test("Windows resize with a held Esc and no continuation", () {
      final port = FakePort(
        windows: true,
        arrivals: [Arrival.text(0, esc), Arrival.resize(10, 50, 10)],
      );
      runReader(port);
      expect(port.sent.map((s) => s.$1), [
        const Duration(milliseconds: 10),
        const Duration(milliseconds: 50),
      ]);
      expect(InputDecoder().addAll(port.tokens), [
        const ResizeEvent(50, 10),
        key(Key.escape),
      ]);
    });
  });
}
