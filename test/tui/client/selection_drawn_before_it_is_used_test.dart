import 'package:test/test.dart';

import 'selection_rig.dart';

/// An idle client on `gpt-6.3-astra` with a pick of `gpt-6.1-sol` sent.
SteerRig _picked() {
  final rig = SteerRig()..hello(model: astra);
  rig.pickModel(sol);
  return rig;
}

void main() {
  test('Enter right after a model change', () {
    final rig = _picked();
    rig.write('fix it');

    rig.enter();
    expect(rig.submits, isEmpty);
    rig.accept(model: sol);
    expect(rig.submits, isEmpty);

    expect(rig.statusDrawn(), contains(sol));
    expect(rig.submitted, ['fix it']);
  });

  test('Idle Alt+M waits on a selection', () {
    final rig = _picked();
    rig.write('review the migration');

    rig.altM();
    rig.accept(model: sol);
    expect(rig.submits, isEmpty);
    expect(rig.steers, isEmpty);

    expect(rig.statusDrawn(), contains(sol));
    expect(rig.submitted, ['review the migration']);
  });

  test('Idle Alt+M on a refused selection', () {
    final rig = _picked();
    rig.write('review the migration');

    rig.altM();
    rig.selectRefused('unknown model');
    rig.frame();

    expect(rig.submits, isEmpty);
    expect(rig.draft, 'review the migration');
  });

  test('Edit after acceptance, before the frame, with Alt+M', () {
    final rig = _picked();
    rig.write('review the migration');
    rig.altM();
    rig.accept(model: sol);

    rig.char('!');
    rig.frame();

    expect(rig.submits, isEmpty);
    expect(rig.draft, 'review the migration!');
  });

  test('Paste while Enter waits', () {
    final rig = _picked();
    rig.write('fix it');
    rig.enter();

    rig.paste(' and the docs');
    rig.accept(model: sol);
    rig.frame();

    expect(rig.submits, isEmpty);
    expect(rig.draft, 'fix it and the docs');
  });

  test('Clear while Enter waits on a refusal', () {
    final rig = _picked();
    rig.write('fix it');
    rig.enter();

    rig.ctrlC();
    rig.selectRefused('unknown model');
    rig.frame();

    expect(rig.submits, isEmpty);
    expect(rig.draft, isEmpty);
  });

  test('Change after the reply, before the frame', () {
    final rig = _picked();
    rig.write('fix it');
    rig.enter();
    rig.accept(model: sol);

    rig.char('s');
    rig.frame();

    expect(rig.submits, isEmpty);
    expect(rig.draft, 'fix its');
  });

  test('Effort change before the queue is sent', () {
    final rig = SteerRig()..hello(effort: 'medium');
    rig.start('go');
    rig.queue('A');
    rig.pickEffort('high');

    rig.end();
    expect(rig.model.dispatchPending, isTrue);
    rig.accept(effort: 'high');
    expect(rig.submitted, ['go']);

    final drawn = rig.statusDrawn();
    expect(drawn, contains('high'));
    expect(drawn, isNot(contains('(next turn)')));
    expect(rig.submitted, ['go', 'A']);
  });
}
