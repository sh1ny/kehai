/// terminal-client → Dock limits.
library;

import 'package:kehai/src/tui/input/events.dart';
import 'package:kehai/src/tui/model/client_model.dart';
import 'package:kehai/src/tui/view/dock_layout.dart';
import 'package:test/test.dart';

import 'client_support.dart';

const _enter = KeyEvent(Key.enter);
const _esc = KeyEvent(Key.escape);
const _ctrlO = KeyEvent(Key.char, char: 'o', ctrl: true);

/// [key] acquired now on [clock].
KeyEvent _now(KeyEvent key, TestClock clock) =>
    KeyEvent(key.key, char: key.char, ctrl: key.ctrl, time: clock.now);

List<Map<String, Object?>> _sent(List<Effect> effects) => [
  for (final e in effects)
    if (e is SendCommand) e.command,
];

void main() {
  test('Long target at the minimum size', () {
    final clock = TestClock();
    final model = sizedModel(60, 12, clock: clock);
    // Nine rows of path at 60 columns.
    final path = 'lib/${'d' * 520}.dart';
    openPermission(model, 'write', {
      'path': path,
      'target': path,
      'outside': false,
      'content': 'x\n',
    });
    final dock = frameOf(model);
    expect(dock.rows, hasLength(12));
    final target = dock.texts(RowKind.target);
    expect(target, hasLength(6));
    expect(target.first, path.substring(0, 60));
    expect(target.last, targetContinues);
    expect(dock.count(RowKind.choice), 1);
    expect(dock.texts(RowKind.choice).single, contains('once'));
    expect(dock.count(RowKind.transcript), 2);

    model.frameWritten(dock);
    clock.now = const Duration(milliseconds: 400);
    // Allow does nothing before the detail view was drawn.
    expect(_sent(model.handle(_now(_enter, clock))), isEmpty);
    model.handle(_now(_ctrlO, clock));
    model.handle(_now(_esc, clock));
    model.frameWritten(frameOf(model));
    clock.now = const Duration(milliseconds: 800);
    expect(_sent(model.handle(_now(_enter, clock))), isEmpty);

    // A written frame of the detail view draws the whole target.
    model.handle(_now(_ctrlO, clock));
    final detail = frameOf(model);
    expect(detail.texts(RowKind.detail).join(), contains(path));
    model.frameWritten(detail);
    model.handle(_now(_esc, clock));
    // Closing it starts the arming delay again.
    model.frameWritten(frameOf(model));
    clock.now = const Duration(milliseconds: 900);
    expect(_sent(model.handle(_now(_enter, clock))), isEmpty);
    clock.now = const Duration(milliseconds: 1100);
    expect(_sent(model.handle(_now(_enter, clock))), [
      {'type': 'answer', 'key': 'call-1', 'text': 'allow'},
    ]);

    // Esc denies once the arming delay has passed, without the detail view.
    final other = sizedModel(60, 12, clock: clock..now = Duration.zero);
    openPermission(other, 'write', {
      'path': path,
      'target': path,
      'outside': false,
      'content': 'x\n',
    });
    other.frameWritten(frameOf(other));
    clock.now = const Duration(milliseconds: 100);
    expect(_sent(other.handle(_now(_esc, clock))), isEmpty);
    clock.now = const Duration(milliseconds: 300);
    expect(_sent(other.handle(_now(_esc, clock))), [
      {'type': 'answer', 'key': 'call-1', 'text': 'deny'},
    ]);
  });

  test('Everything at once at the minimum size', () {
    final model = sizedModel(60, 12);
    runTurn(model);
    queueMessages(model, 5);
    model.draft.replace('1\n2\n3\n4\n5\n6');
    openPermission(model, 'bash', {'command': 'echo ${'w' * 520}'});
    final frame = frameOf(model);
    expect(frame.rows, hasLength(12));
    expect(frame.count(RowKind.status), 1);
    expect(frame.count(RowKind.working), 1);
    expect(frame.count(RowKind.composer), 1);
    expect(frame.count(RowKind.transcript), 2);
    expect(frame.count(RowKind.promptTitle), 1);
    expect(frame.count(RowKind.choice), 1);
    expect(frame.texts(RowKind.queue), ['5 queued']);
    final target = frame.texts(RowKind.target);
    expect(target, hasLength(4));
    expect(target.last, targetContinues);
  });
}
