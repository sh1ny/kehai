import 'package:kehai/src/tui/input/decoder.dart';
import 'package:kehai/src/tui/input/events.dart';
import 'package:test/test.dart';

import 'fake_port.dart';
import 'support.dart';

List<Arrival> _fillCredit() => [
  Arrival.text(0, 'a'),
  Arrival.text(30, 'b'),
  Arrival.text(60, 'c'),
  Arrival.text(100, 'd'),
];

List<Segment> _segments(FakePort port) => [
  for (final token in port.tokens)
    if (token is BytesToken) ...token.segments,
];

void main() {
  group('Acquisition time per segment', () {
    test('Held ESC sent with its continuation', () {
      final port = FakePort(
        windows: true,
        arrivals: [
          Arrival.text(290, esc),
          Arrival.text(310, '[13;28;13;1;0;1_x'),
        ],
      );
      runReader(port);
      final batch = port.sent.single.$2.single as BytesToken;
      expect(batch.segments.map((s) => s.time.inMilliseconds), [290, 310]);
      expect(batch.segments.first.bytes, b(esc));
      expect(InputDecoder().addAll(port.tokens), [
        key(Key.enter, ms: 290),
        ch('x', ms: 310),
      ]);
    });

    test("Timeout carries the ESC's time", () {
      final port = FakePort(windows: false, arrivals: [Arrival.text(280, esc)]);
      runReader(port);
      final token = port.sent.single.$2.single as EscTimeoutToken;
      expect(token.time, const Duration(milliseconds: 280));
      expect(port.sent.single.$1, const Duration(milliseconds: 330));
      expect(InputDecoder().addAll(port.tokens), [key(Key.escape, ms: 280)]);
    });

    test('Read after a credit stall', () {
      final port = FakePort(
        windows: false,
        autoAck: false,
        ackTimesMs: [2000],
        arrivals: [..._fillCredit(), Arrival.text(500, '\r')],
      );
      runReader(port);
      final last = _segments(port).last;
      expect(last.bytes, b('\r'));
      expect(last.time, const Duration(milliseconds: 2000));
      expect(last.afterStall, isTrue);
      expect(_segments(port).take(4).every((s) => !s.afterStall), isTrue);
    });

    test('Windows backlog over three reads', () {
      final backlog = '${'x' * 1250}\r${'y' * 49}';
      final port = FakePort(
        windows: true,
        autoAck: false,
        ackTimesMs: [1000, 1000, 1000, 1000, 1001, 1001, 1001, 1001],
        arrivals: [
          ..._fillCredit(),
          Arrival.text(500, backlog),
          Arrival.text(1500, 'z'),
        ],
      );
      runReader(port);
      expect(port.reads.skip(4).map((r) => r.$2), [512, 512, 276, 1]);
      final segments = _segments(port).skip(4).toList();
      expect(segments.map((s) => s.afterStall), [true, true, true, false]);
      final enter = InputDecoder()
          .addAll(port.tokens)
          .whereType<KeyEvent>()
          .singleWhere((k) => k.key == Key.enter);
      expect(enter.afterStall, isTrue);
    });

    test('POSIX backlog over two reads', () {
      final port = FakePort(
        windows: false,
        bytesPerRead: 10,
        autoAck: false,
        ackTimesMs: [1000, 1000, 1000, 1000, 1001, 1001, 1001, 1001],
        arrivals: [
          ..._fillCredit(),
          Arrival.text(500, 'x' * 15),
          Arrival.text(1500, 'z'),
        ],
      );
      runReader(port);
      final segments = _segments(port).skip(4).toList();
      expect(segments.map((s) => s.bytes.length), [10, 5, 1]);
      expect(segments.map((s) => s.afterStall), [true, true, false]);
    });

    test('Key spanning the end of the backlog', () {
      final port = FakePort(
        windows: true,
        autoAck: false,
        ackTimesMs: [1000, 1000, 1000, 1000, 1001, 1001, 1001, 1001],
        arrivals: [
          ..._fillCredit(),
          Arrival.text(500, 'xx$esc'),
          Arrival.text(1020, '[13;28;13;1;0;1_'),
        ],
      );
      runReader(port);
      final events = InputDecoder().addAll(port.tokens).whereType<KeyEvent>();
      final enter = events.singleWhere((k) => k.key == Key.enter);
      expect(enter.afterStall, isTrue);
      expect(enter.time, const Duration(milliseconds: 1000));
    });
  });
}
