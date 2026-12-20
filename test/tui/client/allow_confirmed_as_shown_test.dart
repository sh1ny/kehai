/// terminal-client → Allow confirmed as shown.
library;

import 'package:kehai/src/tui/input/events.dart';
import 'package:kehai/src/tui/view/dock_layout.dart';
import 'package:test/test.dart';

import 'prompt_rig.dart';

const _left = KeyEvent(Key.left);
const _right = KeyEvent(Key.right);
const _down = KeyEvent(Key.down);
const _enter = KeyEvent(Key.enter);
const _two = KeyEvent(Key.char, char: '2');

/// An armed `dart test a.dart` prompt with a session grant.
PromptRig _armed() {
  final rig = PromptRig();
  rig.bash('call-1', ['dart', 'test', 'a.dart']);
  rig.arm();
  return rig;
}

/// [keys] acquired together in one batch, after the last written frame.
void _batch(PromptRig rig, List<KeyEvent> keys) {
  final ms = rig.now;
  for (final key in keys) {
    rig.key(key, ms: ms);
  }
}

void main() {
  test('Prefix shortened and confirmed in one batch', () {
    final rig = _armed();
    rig.down();
    rig.right();
    expect(rig.frame().texts(RowKind.choice)[1], contains('exact 3 words'));
    rig.at(rig.now + 10);
    _batch(rig, [_left, _enter]);
    expect(rig.answers, isEmpty);

    expect(rig.frame().texts(RowKind.choice)[1], contains('prefix 2 of 3'));
    rig.at(rig.now + 10);
    rig.enter();
    expect(rig.answers.single, {
      'type': 'answer',
      'key': 'call-1',
      'text': 'allow-session',
      'prefix': 2,
    });
  });

  test('Choice changed and confirmed in one batch', () {
    final rig = _armed();
    _batch(rig, [_down, _enter]);
    expect(rig.answers, isEmpty);
    rig.frame();
    rig.at(rig.now + 10);
    rig.enter();
    expect(rig.answers.single['text'], 'allow-session');

    // A plain allow counts only when a frame drew it selected too.
    final plain = PromptRig();
    plain.permission('call-2', 'write', {'path': 'a.txt', 'content': 'a'});
    plain.down();
    plain.arm();
    _batch(plain, [const KeyEvent(Key.up), _enter]);
    expect(plain.answers, isEmpty);
    plain.frame();
    plain.at(plain.now + 10);
    plain.enter();
    expect(plain.answers.single['text'], 'allow');
  });

  test('Digit for a choice not yet shown', () {
    final rig = _armed();
    rig.down();
    rig.frame();
    rig.at(rig.now + 10);
    _batch(rig, [_right, _two]);
    expect(rig.answers, isEmpty);
    rig.frame();
    rig.at(rig.now + 10);
    rig.digit(2);
    expect(rig.answers.single['prefix'], 3);
  });
}
