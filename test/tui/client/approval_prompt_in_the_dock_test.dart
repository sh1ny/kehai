/// terminal-client → Approval prompt in the dock.
library;

import 'package:kehai/src/tui/view/dock_layout.dart';
import 'package:test/test.dart';

import 'client_support.dart';
import 'prompt_rig.dart';

/// The choice row that holds `session`.
String _sessionRow(PromptRig rig) =>
    sessionRow(frameOf(rig.model).texts(RowKind.choice));

void main() {
  test('Allow for this session with a prefix', () {
    final rig = PromptRig();
    rig.bash('call-1', ['dart', 'test', 'test/a_test.dart']);
    rig.arm();
    expect(
      frameOf(rig.model).texts(RowKind.choice).join(' '),
      allOf(contains('▸ 1 once'), contains('2 session'), contains('3 deny')),
    );
    rig.down();
    expect(
      _sessionRow(rig),
      contains(
        '▸ 2 session · prefix 2 of 3 words · any workspace dir: dart test',
      ),
    );

    rig.right();
    expect(_sessionRow(rig), contains('exact 3 words'));
    expect(_sessionRow(rig), endsWith('dart test test/a_test.dart'));
    rig.right();
    expect(_sessionRow(rig), contains('exact 3 words'));
    rig.left();
    expect(_sessionRow(rig), contains('prefix 2 of 3 words'));
    expect(rig.model.dockPrompt?.selected, 1);
    // At the proposal Left no longer shortens: it moves the selection.
    rig.left();
    expect(rig.model.dockPrompt?.selected, 0);

    rig.down();
    expect(_sessionRow(rig), contains('prefix 2 of 3 words'));
    rig.right();
    rig.frame();
    rig.at(rig.now + 10);
    rig.enter();
    expect(rig.answers.single, {
      'type': 'answer',
      'key': 'call-1',
      'text': 'allow-session',
      'prefix': 3,
    });
  });

  test('Refused answer', () {
    final rig = PromptRig();
    rig.permission('call-1', 'write', {'path': 'a.txt', 'content': 'a'});
    rig.arm();
    rig.enter();
    rig.answerRefused('prompt not open: call-1');
    expect(rig.model.prompts.active?.key, 'call-1');
    expect(rig.model.notice, 'prompt not open: call-1');
    expect(rig.model.answerInFlight, isFalse);
  });
}
