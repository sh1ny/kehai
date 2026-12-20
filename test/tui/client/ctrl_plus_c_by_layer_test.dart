/// terminal-client → Ctrl+C by layer.
library;

import 'package:kehai/src/tui/view/dock_layout.dart';
import 'package:test/test.dart';

import 'client_support.dart';
import 'prompt_rig.dart';

void main() {
  test('Ctrl+C in the answer editor', () {
    final rig = PromptRig();
    rig.runTurn();
    rig.model.draft.replace('fix the parser');
    rig.question('q-1', 'Branch?', allowText: true);
    expect(rig.model.answering, isTrue);
    rig.type('main');
    rig.ctrlC();
    expect(rig.model.answer.text, isEmpty);
    expect(rig.interrupts, 0);
    rig.ctrlC();
    expect(rig.interrupts, 1);
    rig.withdraw('q-1');
    expect(rig.model.answering, isFalse);
    expect(rig.model.draft.text, 'fix the parser');
    expect(rig.answers, isEmpty);
  });

  test('Ctrl+C with a prompt open', () {
    final rig = PromptRig();
    rig.runTurn();
    rig.permission('call-1', 'bash', {'command': 'dart test'});
    rig.arm();
    rig.ctrlC();
    expect(rig.interrupts, 1);
    expect(rig.answers, isEmpty);
  });

  test('Ctrl+C with a draft during a turn', () {
    final rig = PromptRig();
    rig.runTurn();
    rig.model.draft.replace('half written');
    rig.ctrlC();
    expect(rig.model.draft.text, isEmpty);
    expect(rig.commands, isEmpty);
    rig.ctrlC();
    expect(rig.interrupts, 1);
  });

  test('Ctrl+C idle', () {
    final rig = PromptRig();
    rig.ctrlC();
    expect(rig.commands, isEmpty);
    expect(rig.model.notice, 'Ctrl+D or /quit exits');
    final frame = frameOf(rig.model);
    expect(frame.count(RowKind.composer), greaterThan(0));
  });
}
