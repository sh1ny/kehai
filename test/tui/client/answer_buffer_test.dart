/// terminal-client → Answer buffer.
library;

import 'package:kehai/src/tui/input/events.dart';
import 'package:test/test.dart';

import '../input/composer_support.dart'
    show altM, emptySnapshot, filler, kib, sent, startTurn;
import 'prompt_rig.dart';

void main() {
  test('Near-full draft set aside', () {
    final rig = PromptRig();
    final draft = filler(3994 * kib);
    rig.model.draft.replace(draft);
    rig.question('q-1', 'Notes?', choices: ['none'], allowText: true);
    rig.arm();
    rig.digit(2);
    expect(rig.model.answering, isTrue);
    rig.tree.input(PasteEvent('p' * (300 * kib)));
    expect(rig.model.answer.text, isEmpty);
    expect(rig.model.notice, isNotNull);
    rig.esc();
    expect(rig.model.answering, isFalse);
    expect(rig.model.draft.text, draft);
  });

  test('Steer returned while answering', () {
    final rig = PromptRig();
    final model = rig.model;
    rig.event(emptySnapshot());
    startTurn(model, 'go');
    model.draft.replace('use the fake clock');
    final steer = sent(model.handle(altM), 'steer').single['id'];
    expect(model.draft.text, isEmpty);

    rig.question('q-1', 'Branch?', allowText: true);
    rig.type('main');
    rig.event({'type': 'error', 'to': steer, 'message': 'no running exchange'});
    expect(model.answer.text, 'main');

    rig.esc();
    expect(model.answering, isFalse);
    expect(model.draft.text, startsWith('use the fake clock'));
  });
}
