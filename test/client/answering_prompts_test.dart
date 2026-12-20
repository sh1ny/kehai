/// line-client → Answering prompts: characterization of a known gap that
/// the line client keeps unchanged.
library;

import 'package:test/test.dart';

import '../support/client_support.dart';

void main() {
  test('Late refusal after a withdrawal', () async {
    final rig = clientRig();
    await rig.start();
    rig.type('run it');
    await rig.settle();
    await rig.prompt('cA', 'bash', {'command': 'dart analyze'});
    await rig.prompt('cB', 'write', {'path': 'lib/b.dart'});

    rig.type('1');
    await rig.settle();
    await rig.emit({'type': 'withdraw', 'key': 'cA'});
    expect(rig.out.lines, contains('permission: write lib/b.dart'));
    rig.type('1');
    await rig.settle();
    expect(rig.engine.sentOfType('answer'), [
      {'type': 'answer', 'key': 'cA', 'text': 'allow'},
      {'type': 'answer', 'key': 'cB', 'text': 'allow'},
    ], reason: 'two answers outstanding');

    // A's refusal arrives and is taken as settling B's answer.
    await rig.emit({
      'type': 'error',
      'to': 'answer',
      'message': 'no open question cA',
    });
    final shown = rig.out.lines.length;
    rig.type('2');
    await rig.settle();

    expect(rig.engine.sentOfType('answer'), [
      {'type': 'answer', 'key': 'cA', 'text': 'allow'},
      {'type': 'answer', 'key': 'cB', 'text': 'allow'},
      {'type': 'answer', 'key': 'cB', 'text': 'deny'},
    ], reason: 'a second answer for B before its first reply');
    expect(
      rig.out.lines.skip(shown),
      isNot(contains(startsWith('permission:'))),
      reason: 'B stays the active prompt',
    );
  });
}
