/// terminal-client → Queued input and steering.
library;

import 'package:test/test.dart';

import 'steer_rig.dart';

void main() {
  test('Queue sent after the turn', () {
    final rig = SteerRig()..start('go');
    rig.queue('also run analyze');
    expect(rig.submits, hasLength(1));
    expect(rig.model.queue, ['also run analyze']);

    rig.end();

    expect(rig.submits, hasLength(2));
    expect(rig.submits.last['text'], 'also run analyze');
    expect(rig.model.queue, isEmpty);
  });

  test('End found in a snapshot', () {
    final rig = SteerRig()..start('go');
    rig.queue('also run analyze');
    // The completing update is lost; the snapshot after the resync holds
    // the request completed `done`.
    rig.resync(TreeBuilder()..exchange('x-00000001', rig.turn, prompt: 'go'));

    expect(rig.submits, hasLength(2));
    expect(rig.submits.last['text'], 'also run analyze');
  });

  test('End seen twice', () {
    final rig = SteerRig()..start('go');
    rig.queue('also run analyze');
    rig.end();
    rig.resync(TreeBuilder()..exchange('x-00000001', rig.turn, prompt: 'go'));

    expect(rig.submits, hasLength(2));
  });

  test('Queue after an interrupt', () {
    final rig = SteerRig()..start('go');
    rig.queue('one');
    rig.queue('two');
    rig.esc();
    rig.prompt.interruptReplied();

    expect(rig.submits, hasLength(1));
    expect(rig.model.queue, ['one', 'two']);

    rig.end(state: 'cancelled');

    expect(rig.submits, hasLength(1));
    expect(rig.model.queue, isEmpty);
    expect(rig.draft, 'one\n\ntwo');
  });
}
