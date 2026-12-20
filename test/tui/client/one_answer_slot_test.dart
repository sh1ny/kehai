/// terminal-client → One answer slot.
library;

import 'package:test/test.dart';

import 'prompt_rig.dart';

void main() {
  test('Prompt model removal keeps the slot', () {
    final rig = PromptRig();
    rig.permission('call-a', 'write', {'path': 'a.txt', 'content': 'a'});
    rig.permission('call-b', 'write', {'path': 'b.txt', 'content': 'b'});
    rig.arm();
    rig.enter();
    expect(rig.answers, hasLength(1));
    expect(rig.answers.single['key'], 'call-a');

    rig.withdraw('call-a');
    expect(rig.model.prompts.active?.key, 'call-b');
    expect(rig.model.answerInFlight, isTrue);

    rig.arm();
    rig.enter();
    expect(rig.answers, hasLength(1));
    expect(rig.model.notice, 'waiting for the previous answer');
    expect(rig.model.prompts.active?.key, 'call-b');
  });
}
