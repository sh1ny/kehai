/// terminal-client → Typed answers.
library;

import 'package:kehai/src/tui/input/events.dart';
import 'package:test/test.dart';

import 'prompt_rig.dart';

void main() {
  test('Free-text question over a draft', () {
    final rig = PromptRig();
    rig.model.draft.replace('fix the parser');
    rig.question('q-1', 'Branch?', allowText: true);
    rig.arm();
    rig.type('use main');
    expect(rig.model.draft.text, 'fix the parser');
    rig.enter();
    expect(rig.answers.single, {
      'type': 'answer',
      'key': 'q-1',
      'text': 'use main',
    });
    expect(rig.model.answering, isFalse);
    expect(rig.model.draft.text, 'fix the parser');
  });

  test('Choices and free text', () {
    final rig = PromptRig();
    rig.question('q-1', 'Branch?', choices: ['main', 'dev'], allowText: true);
    final rows = rig.choices.join(' ');
    expect(
      rows,
      allOf(
        contains('1 main'),
        contains('2 dev'),
        contains('3 type an answer'),
      ),
    );
    expect(rows.indexOf('dev'), lessThan(rows.indexOf('type an answer')));
  });

  test('Question withdrawn while typing', () {
    final rig = PromptRig();
    rig.model.draft.replace('fix the parser');
    rig.question('q-1', 'Branch?', allowText: true);
    rig.type('dev');
    rig.withdraw('q-1');
    expect(rig.model.answering, isFalse);
    expect(rig.model.draft.text, 'fix the parser');
    expect(rig.answers, isEmpty);
  });

  test('Oversized answer', () {
    final rig = PromptRig();
    rig.question('q-1', 'Paste the log', allowText: true);
    rig.arm();
    final big = 'x' * (1024 * 1024);
    rig.tree.input(PasteEvent(big));
    expect(rig.model.answer.text, big);
    rig.enter();
    expect(rig.answers, isEmpty);
    expect(rig.model.notice, 'answer too large to send (limit 1 MiB)');
    expect(rig.model.answering, isTrue);
    expect(rig.model.answer.text, big);
  });
}
