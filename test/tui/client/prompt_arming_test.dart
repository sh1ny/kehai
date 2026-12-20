/// terminal-client → Prompt arming.
library;

import 'package:test/test.dart';

import 'prompt_rig.dart';

void _write(PromptRig rig) =>
    rig.permission('call-1', 'write', {'path': 'a.txt', 'content': 'a'});

void main() {
  test('Arming delay', () {
    final rig = PromptRig();
    _write(rig);
    rig.frame();
    rig.at(100);
    rig.enter();
    expect(rig.answers, isEmpty);
    rig.at(299);
    rig.enter();
    expect(rig.answers, isEmpty);
    rig.at(300);
    rig.enter();
    expect(rig.answers.single, {
      'type': 'answer',
      'key': 'call-1',
      'text': 'allow',
    });
  });

  test('Key read before the prompt was drawn', () {
    final rig = PromptRig();
    rig.frame();
    rig.at(50);
    _write(rig);
    rig.at(200);
    rig.frame();
    rig.at(450);
    rig.enter(ms: 100);
    expect(rig.answers, isEmpty);
  });

  test('Second prompt', () {
    final rig = PromptRig();
    _write(rig);
    rig.permission('call-2', 'write', {'path': 'b.txt', 'content': 'b'});
    rig.arm();
    rig.enter();
    expect(rig.answers.single['key'], 'call-1');
    rig.answerAccepted('call-1');
    expect(rig.model.prompts.active?.key, 'call-2');

    rig.at(1000);
    rig.frame();
    rig.at(1100);
    rig.enter();
    expect(rig.answers, hasLength(1));
    rig.at(1300);
    rig.enter();
    expect(rig.answers, hasLength(2));
    expect(rig.answers.last['key'], 'call-2');
  });

  test('Overlay over the prompt', () {
    final rig = PromptRig();
    _write(rig);
    rig.arm();
    rig.ctrlO();
    rig.frame();
    rig.at(rig.now + 50);
    rig.ctrlO();
    rig.frame();
    rig.at(rig.now + 100);
    rig.enter();
    expect(rig.answers, isEmpty);
    rig.at(rig.now + 200);
    rig.enter();
    expect(rig.answers, hasLength(1));
  });
}
