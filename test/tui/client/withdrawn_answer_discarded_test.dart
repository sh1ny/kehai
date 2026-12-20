/// terminal-client → Withdrawn answer discarded.
library;

import 'package:test/test.dart';

import 'prompt_rig.dart';

void main() {
  test('Question withdrawn while typing', () {
    final rig = PromptRig();
    rig.model.draft.replace('fix the parser');
    rig.question('q-1', 'Branch?', allowText: true);
    rig.type('use main');
    rig.withdraw('q-1');
    expect(rig.model.answering, isFalse);
    expect(rig.model.draft.text, 'fix the parser');

    rig.question('q-2', 'Tag?', choices: ['v1'], allowText: true);
    rig.arm();
    rig.digit(2);
    expect(rig.model.answering, isTrue);
    expect(rig.model.answer.text, isEmpty);
    expect(rig.answers, isEmpty);
  });
}
