/// terminal-client → Inspection before allowing a long target.
library;

import 'package:kehai/src/tui/view/dock_layout.dart';
import 'package:test/test.dart';

import 'client_support.dart';
import 'prompt_rig.dart';

/// A command whose target does not fit the dock.
final _long = ['echo', for (var i = 0; i < 300; i++) 'word$i'];

/// Selects `session`, lets a frame draw it, and presses Enter.
void _chooseSession(PromptRig rig) {
  rig.down();
  rig.frame();
  rig.at(rig.now + 10);
  rig.enter();
}

/// Draws the prompt and waits 400 ms.
void _drawnAgain(PromptRig rig) {
  rig.frame();
  rig.at(rig.now + 400);
}

void main() {
  test('Detail view closed before it was drawn', () {
    final rig = PromptRig();
    rig.bash('call-1', _long);
    expect(rig.frame().targetFits, isFalse);
    rig.ctrlO();
    rig.esc();
    _drawnAgain(rig);
    _chooseSession(rig);
    expect(rig.answers, isEmpty);
    expect(
      frameOf(rig.model).texts(RowKind.target),
      contains('target continues (Ctrl+O)'),
    );
  });

  test('Detail view drawn, then allow', () {
    final rig = PromptRig();
    rig.bash('call-1', _long.take(200).toList());
    expect(rig.frame().targetFits, isFalse);
    rig.ctrlO();
    final detail = rig.frame();
    expect(detail.detailWhole, isTrue);
    rig.esc();
    _drawnAgain(rig);
    _chooseSession(rig);
    expect(rig.answers.single['text'], 'allow-session');
  });

  test('Target longer than the detail view, closed early', () {
    final rig = PromptRig(columns: 60, rows: 12);
    rig.bash('call-1', _long.take(180).toList());
    rig.frame();
    rig.ctrlO();
    final first = rig.frame();
    expect(first.targetRows, greaterThanOrEqualTo(20));
    expect(first.detailTo, lessThan(first.targetRows));
    rig.esc();
    _drawnAgain(rig);
    _chooseSession(rig);
    expect(rig.answers, isEmpty);
  });

  test('Target longer than the detail view, scrolled through', () {
    final rig = PromptRig(columns: 60, rows: 12);
    rig.bash('call-1', _long.take(180).toList());
    rig.frame();
    rig.inspect();
    _drawnAgain(rig);
    _chooseSession(rig);
    expect(rig.answers.single['text'], 'allow-session');
  });

  test('Target revised after inspection', () {
    final rig = PromptRig(columns: 60, rows: 12);
    final argv = _long.take(180).toList();
    rig.bash('call-1', argv, extra: {'revision': 1});
    rig.frame();
    rig.inspect();
    rig.bash('call-1', argv, extra: {'revision': 2});
    _drawnAgain(rig);
    _chooseSession(rig);
    expect(rig.answers, isEmpty);

    rig.inspect();
    rig.frame();
    rig.at(rig.now + 10);
    rig.enter();
    expect(rig.answers.single['text'], 'allow-session');
  });

  test('Deny without inspection', () {
    final rig = PromptRig();
    rig.bash('call-1', _long);
    expect(rig.frame().targetFits, isFalse);
    rig.at(400);
    rig.esc();
    expect(rig.answers.single, {
      'type': 'answer',
      'key': 'call-1',
      'text': 'deny',
    });
  });
}
