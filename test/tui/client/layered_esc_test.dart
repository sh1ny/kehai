/// terminal-client → Layered Esc.
library;

import 'package:kehai/src/tui/model/client_model.dart';
import 'package:test/test.dart';

import 'prompt_rig.dart';

/// Permission prompt A answered and withdrawn, leaving B active and A's
/// answer in flight.
void _slotHeldOverB(PromptRig rig, Map<String, Object?> inputB) {
  rig.permission('call-a', 'write', {'path': 'a.txt', 'content': 'a'});
  rig.permission('call-b', 'bash', inputB);
  rig.arm();
  rig.enter();
  expect(rig.answers.single['key'], 'call-a');
  rig.withdraw('call-a');
  expect(rig.model.prompts.active?.key, 'call-b');
  rig.arm();
}

void main() {
  test('Esc while the answer slot is held', () {
    final rig = PromptRig();
    rig.runTurn();
    _slotHeldOverB(rig, {'command': 'dart test'});
    rig.esc();
    expect(rig.answers, hasLength(1));
    expect(rig.model.notice, 'waiting for the previous answer');
    expect(rig.model.prompts.active?.key, 'call-b');

    rig.answerRefused('question withdrawn');
    rig.esc();
    expect(rig.answers.last, {
      'type': 'answer',
      'key': 'call-b',
      'text': 'deny',
    });
    expect(rig.answers, hasLength(2));
    expect(rig.interrupts, 0);
  });

  test('Numbered deny while the answer slot is held', () {
    final rig = PromptRig(columns: 60, rows: 12);
    _slotHeldOverB(rig, {'command': 'echo ${'x' * 4000}'});
    expect(rig.frame().targetFits, isFalse);
    rig.digit(2);
    expect(rig.answers, hasLength(1));
    expect(rig.model.notice, 'waiting for the previous answer');

    rig.answerRefused('question withdrawn');
    rig.digit(2);
    expect(rig.answers, hasLength(2));
    expect(rig.answers.last['text'], 'deny');
    rig.digit(2);
    expect(rig.answers, hasLength(2));
  });

  test('Overlay over a running turn', () {
    final rig = PromptRig();
    rig.runTurn();
    rig.model.draft.replace('/sense');
    rig.enter();
    expect(rig.model.overlay, isA<CommandOverlay>());
    rig.esc();
    expect(rig.model.overlay, isNull);
    expect(rig.interrupts, 0);
    rig.esc();
    expect(rig.interrupts, 1);
  });

  test('Permission prompt open', () {
    final rig = PromptRig();
    rig.runTurn();
    rig.permission('call-1', 'bash', {'command': 'rm -rf build'});
    rig.arm();
    rig.esc();
    expect(rig.answers.single, {
      'type': 'answer',
      'key': 'call-1',
      'text': 'deny',
    });
    expect(rig.interrupts, 0);
  });
}
