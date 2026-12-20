/// terminal-client → Answer slot outlives a withdrawn prompt.
library;

import 'package:test/test.dart';

import 'prompt_rig.dart';

/// Opens free-text question A, answers it and has the engine withdraw it,
/// leaving its answer in flight.
void _answerThenWithdraw(PromptRig rig, {void Function()? queueNext}) {
  rig.question('q-a', 'Branch?', allowText: true);
  queueNext?.call();
  rig.arm();
  rig.type('main');
  rig.enter();
  expect(rig.answers.single, {'type': 'answer', 'key': 'q-a', 'text': 'main'});
  rig.withdraw('q-a');
  expect(rig.model.answerInFlight, isTrue);
}

void main() {
  test('Withdrawn after answering', () {
    final rig = PromptRig();
    _answerThenWithdraw(
      rig,
      queueNext: () => rig.question('q-b', 'Tag?', allowText: true),
    );
    expect(rig.model.prompts.active?.key, 'q-b');
    expect(rig.model.answering, isTrue);
    rig.arm();
    rig.type('v2');
    rig.enter();
    expect(rig.answers, hasLength(1));
    expect(rig.model.notice, 'waiting for the previous answer');
    expect(rig.model.answer.text, 'v2');

    rig.answerRefused('question withdrawn');
    expect(rig.model.answerInFlight, isFalse);
    expect(rig.model.notice, isNot('question withdrawn'));

    rig.enter();
    expect(rig.answers, hasLength(2));
    expect(rig.answers.last, {'type': 'answer', 'key': 'q-b', 'text': 'v2'});
  });

  test('Entering the editor while waiting', () {
    final rig = PromptRig();
    _answerThenWithdraw(
      rig,
      queueNext: () => rig.question(
        'q-b',
        'Deploy to?',
        choices: ['main', 'dev'],
        allowText: true,
      ),
    );
    expect(rig.choices.last, contains('type an answer'));
    rig.arm();
    rig.digit(3);
    expect(rig.model.answering, isTrue);
    rig.type('staging');
    rig.enter();
    expect(rig.answers, hasLength(1));
    expect(rig.model.notice, 'waiting for the previous answer');

    rig.answerRefused('question withdrawn');
    rig.enter();
    expect(rig.answers, hasLength(2));
    expect(rig.answers.last['text'], 'staging');
    rig.enter();
    expect(rig.answers, hasLength(2));
  });

  test('Next prompt withdrawn while waiting', () {
    final rig = PromptRig();
    _answerThenWithdraw(
      rig,
      queueNext: () {
        rig.question('q-b', 'Tag?', allowText: true);
        rig.question('q-c', 'Owner?', allowText: true);
      },
    );
    rig.arm();
    rig.type('b-text');
    final charged = rig.model.budgetUsed;
    rig.withdraw('q-b');
    expect(rig.model.prompts.active?.key, 'q-c');
    expect(rig.model.answering, isTrue);
    expect(rig.model.answer.text, isEmpty);
    expect(rig.model.budgetUsed, lessThanOrEqualTo(charged));

    rig.arm();
    rig.type('c-text');
    rig.enter();
    expect(rig.answers, hasLength(1));
    rig.answerRefused('question withdrawn');
    rig.enter();
    expect([for (final a in rig.answers) a['text']], ['main', 'c-text']);
  });

  test('Resync while the slot is held', () {
    final rig = PromptRig();
    _answerThenWithdraw(
      rig,
      queueNext: () => rig.question('q-b', 'Tag?', allowText: true),
    );
    rig.tree.resync();
    expect(rig.model.answerInFlight, isTrue);
    rig.arm();
    rig.type('v2');
    rig.enter();
    expect(rig.answers, hasLength(1));
    expect(rig.model.notice, 'waiting for the previous answer');

    rig.answerRefused('question withdrawn');
    rig.enter();
    expect(rig.answers, hasLength(2));
    expect(rig.answers.last['key'], 'q-b');
  });

  test('Exit while the slot is held', () {
    final rig = PromptRig();
    rig.model.draft.replace('set aside draft');
    _answerThenWithdraw(
      rig,
      queueNext: () => rig.question('q-b', 'Tag?', allowText: true),
    );
    rig.arm();
    rig.type('v2');
    rig.model.beginShutdown();
    rig.answerAccepted('q-a');
    rig.enter();
    expect(rig.answers, hasLength(1));
    expect(rig.model.unsent, [
      ('answer, not sent', 'v2'),
      ('draft, not sent', 'set aside draft'),
    ]);
  });
}
