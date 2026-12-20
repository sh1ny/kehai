/// terminal-client → One interrupt in flight.
library;

import 'package:test/test.dart';

import 'prompt_rig.dart';

/// The tree with exchange 1 [first] and, when [second] is given, a second
/// exchange in that state.
Map<String, Object?> _exchanges(String first, [String? second]) => treeOf(
  exchanges: {
    'x-00000001': {'request': 'r0', 'prompt': 'go', 'state': first, 'first': 1},
    if (second != null)
      'x-00000002': {
        'request': 'r1',
        'prompt': 'again',
        'state': second,
        'first': 5,
      },
  },
);

void main() {
  test('Repeated Esc', () {
    final rig = PromptRig();
    rig.runTurn();
    rig.esc();
    rig.esc();
    rig.esc();
    expect(rig.interrupts, 1);
    rig.interruptReplied();
    rig.tree.snapshot(_exchanges('interrupted'));
    rig.esc();
    expect(rig.interrupts, 1);
  });

  test('Esc then Ctrl+C', () {
    final rig = PromptRig();
    rig.runTurn();
    rig.esc();
    rig.ctrlC();
    expect(rig.interrupts, 1);
    expect(rig.model.notice, isNot('Ctrl+D or /quit exits'));
  });

  test('Delayed interrupt failure then a new exchange', () {
    final rig = PromptRig();
    rig.model.draft.replace('go');
    rig.enter();
    final submit = rig.sent('submit').single['id']! as String;
    rig.event({
      'type': 'reply',
      'to': submit,
      'ok': true,
      'state': 'admitted',
      'exchange': 'x-00000001',
    });
    rig.runTurn();
    rig.model.draft.replace('queued');
    rig.enter();
    expect(rig.model.queue, ['queued']);
    rig.esc();
    rig.esc();
    expect(rig.interrupts, 1);

    rig.tree.snapshot(_exchanges('interrupted'));
    rig.interruptFailed('interrupt failed: no running exchange');
    expect(rig.model.notice, 'interrupt failed: no running exchange');
    expect(rig.sent('submit'), hasLength(1));

    rig.tree.snapshot(_exchanges('interrupted', 'running'));
    expect(rig.interrupts, 1);
    expect(rig.sent('submit'), hasLength(1));
    rig.esc();
    expect(rig.interrupts, 2);
  });
}
