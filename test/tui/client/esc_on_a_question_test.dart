/// terminal-client → Esc on a question.
library;

import 'package:test/test.dart';

import 'prompt_rig.dart';

void main() {
  test('Question open', () {
    final rig = PromptRig();
    rig.runTurn();
    rig.question('q-1', 'Which branch?', choices: ['main', 'dev']);
    rig.arm();
    rig.esc();
    expect(rig.answers, isEmpty);
    expect(rig.interrupts, 1);
    expect(rig.model.prompts.active?.key, 'q-1');
  });
}
