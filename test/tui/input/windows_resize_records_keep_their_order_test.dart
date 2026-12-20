import 'package:kehai/src/tui/input/decoder.dart';
import 'package:kehai/src/tui/input/events.dart';
import 'package:test/test.dart';

import 'fake_port.dart';
import 'support.dart';

List<Arrival> _fillCredit() => [
  Arrival.text(0, 'a'),
  Arrival.text(1, 'b'),
  Arrival.text(2, 'c'),
  Arrival.text(3, 'd$esc'),
];

void main() {
  group('Windows resize records keep their order', () {
    test("Consecutive resize records before a held Esc's continuation", () {
      final port = FakePort(
        windows: true,
        autoAck: false,
        ackTimesMs: [100, 100, 100, 100],
        arrivals: [
          ..._fillCredit(),
          Arrival.resize(10, 80, 24),
          Arrival.resize(11, 60, 20),
          Arrival.resize(12, 50, 10),
          Arrival.text(20, '[200~xy$esc[201~'),
        ],
      );
      runReader(port);
      final events = InputDecoder().addAll(port.tokens);
      expect(events.sublist(4), [
        const ResizeEvent(50, 10),
        const PasteEvent('xy'),
      ]);
    });

    test('Resize records on both sides of a multi-batch paste', () {
      final body = 'q' * 600;
      final port = FakePort(
        windows: true,
        autoAck: false,
        ackTimesMs: [100, 100, 100, 100, 101, 101, 101, 101],
        arrivals: [
          ..._fillCredit(),
          Arrival.resize(10, 80, 24),
          Arrival.text(20, '[200~$body'),
          Arrival.resize(30, 50, 10),
          Arrival.text(40, '$esc[201~'),
        ],
      );
      final core = runReader(port);
      expect(port.reads.every((r) => r.$2 <= 512), isTrue);
      expect(core.holdsResize, isFalse);
      final events = InputDecoder().addAll(port.tokens);
      expect(
        events.whereType<KeyEvent>().where((k) => k.key == Key.escape),
        isEmpty,
      );
      expect(events.sublist(4), [
        const ResizeEvent(80, 24),
        PasteEvent(body),
        const ResizeEvent(50, 10),
      ]);
    });
  });
}
