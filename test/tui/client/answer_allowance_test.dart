/// terminal-client → Answer allowance.
library;

import 'package:kehai/src/tui/input/events.dart';
import 'package:kehai/src/tui/model/client_model.dart';
import 'package:test/test.dart';

import '../input/composer_support.dart' show filler, kib;
import 'prompt_rig.dart';

/// A rig whose draft holds the whole 4 MiB budget.
PromptRig _fullBudget() {
  final rig = PromptRig();
  rig.model.draft.replace(filler(draftBudgetBytes));
  expect(rig.model.budgetUsed, draftBudgetBytes);
  return rig;
}

void main() {
  test('Allowance boundary', () {
    final rig = _fullBudget();
    final draft = rig.model.draft.text;
    rig.question('q-1', 'Notes?', allowText: true);
    expect(rig.model.answering, isTrue);
    rig.tree.input(PasteEvent('a' * (64 * kib)));
    expect(rig.model.answer.bytes, 65536);
    expect(rig.model.notice, isNull);

    rig.type('b');
    expect(rig.model.answer.bytes, 65536);
    expect(rig.model.notice, contains('64 KiB'));
    expect(rig.model.draft.text, draft);
  });

  test('Answering with a full budget', () {
    final rig = _fullBudget();
    final draft = rig.model.draft.text;
    rig.runTurn();
    rig.question('q-1', 'Ship it?', choices: ['now', 'later'], allowText: true);
    rig.arm();
    rig.digit(3);
    expect(rig.model.answering, isTrue);
    rig.type('yes');
    rig.enter();
    expect(rig.answers.single, {'type': 'answer', 'key': 'q-1', 'text': 'yes'});
    expect(rig.model.draft.text, draft);
    expect(rig.model.queue, isEmpty);
    expect(rig.interrupts, 0);
  });
}
