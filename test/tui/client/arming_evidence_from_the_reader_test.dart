/// terminal-client → Arming evidence from the reader.
library;

import 'package:kehai/src/tui/input/decoder.dart';
import 'package:kehai/src/tui/input/events.dart';
import 'package:kehai/src/tui/model/client_model.dart';
import 'package:test/test.dart';

import '../input/fake_port.dart';
import '../input/support.dart' show esc;
import 'prompt_rig.dart';

/// The win32-input-mode record of Enter, after its `ESC`.
const _enterTail = '[13;28;13;1;0;1_';

/// The keys the reader and decoder make of [arrivals].
List<InputEvent> _read(
  List<Arrival> arrivals, {
  bool windows = false,
  bool autoAck = true,
  List<int> ackTimesMs = const [],
}) {
  final port = FakePort(
    windows: windows,
    arrivals: arrivals,
    autoAck: autoAck,
    ackTimesMs: ackTimesMs,
  );
  runReader(port);
  return InputDecoder().addAll(port.tokens);
}

/// Four batches that use the reader's whole credit.
List<Arrival> _fillCredit() => [
  Arrival.text(0, 'a'),
  Arrival.text(30, 'b'),
  Arrival.text(60, 'c'),
  Arrival.text(100, 'd'),
];

/// A drawn write prompt, its first frame written at [ms].
PromptRig _drawn({int ms = 0}) {
  final rig = PromptRig();
  rig.permission('call-1', 'write', {'path': 'a.txt', 'content': 'a'});
  rig.at(ms);
  rig.frame();
  return rig;
}

/// Hands [keys] to the model with the clock at [ms].
void _process(PromptRig rig, List<InputEvent> keys, {required int ms}) {
  rig.at(ms);
  for (final key in keys) {
    rig.tree.input(key);
  }
}

/// Opens the detail view, writes a frame of it, and closes it at [closeMs].
void _detailOpenedAndClosed(PromptRig rig, {required int closeMs}) {
  rig.ctrlO();
  rig.frame();
  rig.at(closeMs);
  rig.ctrlO();
  expect(rig.model.overlay, isNull);
}

void main() {
  test('Overlay opened over a prompt', () {
    final rig = _drawn();
    rig.at(400);
    rig.ctrlO();
    rig.frame();
    rig.at(500);
    rig.ctrlO();
    expect(rig.commands, isEmpty);
    rig.at(600);
    rig.frame();
    rig.at(850);
    rig.enter();
    expect(rig.answers, isEmpty);
    rig.at(900);
    rig.enter();
    expect(rig.answers, hasLength(1));
  });

  test('Main isolate stalled when Enter arrives', () {
    final rig = _drawn();
    final keys = _read([Arrival.text(100, '\r')]);
    _process(rig, keys, ms: 600);
    expect(rig.answers, isEmpty);
  });

  test('Key split across reads at the boundary', () {
    final rig = _drawn();
    final keys = _read(windows: true, [
      Arrival.text(290, '$esc[13;28;1'),
      Arrival.text(310, '3;1;0;1_'),
    ]);
    expect(keys.whereType<KeyEvent>().single.key, Key.enter);
    _process(rig, keys, ms: 400);
    expect(rig.answers, isEmpty);
  });

  test('Key acquired before the overlay closed', () {
    final rig = _drawn();
    _detailOpenedAndClosed(rig, closeMs: 500);
    final keys = _read([Arrival.text(510, '1')]);
    rig.at(520);
    rig.frame();
    _process(rig, keys, ms: 1200);
    expect(rig.answers, isEmpty);
  });

  test('Long idle with frame activity', () {
    final rig = _drawn();
    var most = rig.model.frameLogLength;
    for (var i = 1; i <= 2000; i++) {
      rig.at(i * 300);
      rig.frame();
      if (rig.model.frameLogLength > most) most = rig.model.frameLogLength;
    }
    expect(most, frameLogSize);
    final keys = _read([Arrival.text(600100, '\r')]);
    _process(rig, keys, ms: 600200);
    expect(rig.answers, hasLength(1));
  });

  test('Enter in the last batch before the handoff fills', () {
    final rig = _drawn();
    final keys = _read(autoAck: false, [
      Arrival.text(0, 'a'),
      Arrival.text(30, 'b'),
      Arrival.text(60, 'c'),
      Arrival.text(400, '\r'),
    ]);
    final enter = keys.whereType<KeyEvent>().last;
    expect(enter.time, const Duration(milliseconds: 400));
    expect(enter.afterStall, isFalse);
    _process(rig, keys, ms: 2400);
    expect(rig.answers, hasLength(1));
  });

  test('Enter waiting in the terminal during a stall', () {
    final rig = _drawn();
    final stalled = _read(
      autoAck: false,
      ackTimesMs: [2000],
      [..._fillCredit(), Arrival.text(500, '\r')],
    );
    expect(stalled.whereType<KeyEvent>().last.afterStall, isTrue);
    _process(rig, stalled, ms: 2100);
    expect(rig.answers, isEmpty);

    final fresh = _read([Arrival.text(2500, '\r')]);
    _process(rig, fresh, ms: 2600);
    expect(rig.answers, hasLength(1));
  });

  test('Enter deep in a backlog', () {
    final rig = PromptRig();
    rig.permission('call-1', 'write', {'path': 'a.txt', 'content': 'a'});
    final keys = _read(
      windows: true,
      autoAck: false,
      ackTimesMs: [1000, 1000, 1000, 1000, 1001, 1001, 1001, 1001],
      [..._fillCredit(), Arrival.text(500, '${'x' * 1250}\r${'y' * 49}')],
    );
    rig.at(600);
    rig.frame();
    final enter = keys.whereType<KeyEvent>().singleWhere(
      (k) => k.key == Key.enter,
    );
    expect(enter.afterStall, isTrue);
    _process(rig, keys, ms: 1100);
    expect(rig.answers, isEmpty);
  });

  test('Held ESC across the arming boundary', () {
    final rig = _drawn();
    final keys = _read(windows: true, [
      Arrival.text(290, esc),
      Arrival.text(310, _enterTail),
    ]);
    expect(keys.whereType<KeyEvent>().single.time.inMilliseconds, 290);
    _process(rig, keys, ms: 400);
    expect(rig.answers, isEmpty);
  });

  test('Held ESC across an overlay epoch', () {
    final continued = _drawn();
    final timedOut = _drawn();
    for (final rig in [continued, timedOut]) {
      rig.at(400);
      rig.ctrlO();
      rig.frame();
    }
    final enter = _read(windows: true, [
      Arrival.text(490, esc),
      Arrival.text(560, _enterTail),
    ]);
    final lone = _read([Arrival.text(490, esc)]);
    expect(lone.whereType<KeyEvent>().single.key, Key.escape);
    for (final (rig, keys) in [(continued, enter), (timedOut, lone)]) {
      rig.at(500);
      rig.ctrlO();
      rig.at(550);
      rig.frame();
      _process(rig, keys, ms: 2000);
      expect(rig.answers, isEmpty);
    }
  });

  test('Esc timeout after the cutoff', () {
    final rig = _drawn();
    final keys = _read([Arrival.text(280, esc)]);
    expect(keys.whereType<KeyEvent>().single.time.inMilliseconds, 280);
    _process(rig, keys, ms: 330);
    expect(rig.answers, isEmpty);
    _process(rig, keys, ms: 900);
    expect(rig.answers, isEmpty);
  });
}
