/// terminal-client → Dismissal follows user action.
library;

import 'package:kehai/src/tui/model/client_model.dart';
import 'package:test/test.dart';

import 'steer_rig.dart';

/// A fresh client started on a session whose snapshot holds [steers].
SteerRig _restart(Map<String, Map<String, Object?>> steers) {
  final rig = SteerRig(empty: false);
  final tree = TreeBuilder();
  steers.forEach((id, record) => tree.set('meta/requests/$id', record));
  rig.event(tree.snapshot());
  return rig;
}

/// A running turn whose snapshot is [tree] plus the running exchange.
TreeBuilder _stale(SteerRig rig, String id, String text) =>
    runningTree(rig.turn)
      ..set('meta/requests/$id', SteerRig.steerRecord(text, request: rig.turn));

/// A client listing undelivered steer `s5`.
SteerRig _listing() =>
    _restart({'s5': SteerRig.steerRecord('use the fake clock')});

/// A returned steer `run all tests` edited and submitted after the turn.
(SteerRig, String, String) _resubmitted() {
  final rig = SteerRig()..start('go');
  final s3 = rig.returned('run all tests');
  rig.write('run unit tests');
  rig.end();
  rig.enter();
  return (rig, s3, rig.submits.last['id']! as String);
}

void main() {
  test('Client dies before the user acts', () {
    final rig = SteerRig()..start('go');
    final s3 = rig.returned('run tests');
    expect(rig.dismisses, isEmpty);

    final next = _restart({s3: SteerRig.steerRecord('run tests')});

    expect(next.model.statusText, contains('1 undelivered steers (Alt+U)'));
  });

  test('Stale snapshot after a restore', () {
    final rig = _listing();
    rig.altU();
    rig.enter();
    expect(rig.dismissed, ['s5']);

    rig.resync(
      TreeBuilder()
        ..set('meta/requests/s5', SteerRig.steerRecord('use the fake clock')),
    );
    expect(rig.model.undelivered, isEmpty);
    rig.dismissReplied();

    expect(rig.model.undelivered, isEmpty);
    expect(rig.model.statusText, isNot(contains('undelivered')));
    expect(rig.draft, 'use the fake clock');
  });

  test('Dismissal never recorded', () {
    final rig = _listing();
    rig.altU();
    rig.enter();
    rig.model.commandInputClosed();

    rig.resync(
      TreeBuilder()
        ..set('meta/requests/s5', SteerRig.steerRecord('use the fake clock')),
    );
    expect(rig.model.undelivered, isEmpty);

    expect(_listing().model.undelivered.single.id, 's5');
  });

  test('Stale snapshot after a clear', () {
    final rig = SteerRig()..start('go');
    final s3 = rig.returned('run tests');
    rig.ctrlC();
    expect(rig.dismissed, [s3]);

    rig.resync(_stale(rig, s3, 'run tests'));

    expect(rig.model.undelivered, isEmpty);
  });

  test('Stale snapshot after resubmission', () {
    final (rig, s3, submit) = _resubmitted();
    rig.reply(submit);
    expect(rig.dismissed, [s3]);

    rig.resync(_stale(rig, s3, 'run all tests'));

    expect(rig.model.undelivered, isEmpty);
  });

  test('Resubmitted but dismissal failed', () {
    final (rig, s3, submit) = _resubmitted();
    rig.reply(submit);
    rig.dismissRefused('storage failure');

    final next = _restart({s3: SteerRig.steerRecord('run all tests')});

    expect(next.model.undelivered.single.id, s3);
    expect(next.prompt.commands, isEmpty);
  });

  test('Dismissal refused', () {
    final rig = SteerRig()..start('go');
    final s3 = rig.returned('run tests');
    rig.ctrlC();
    rig.dismissRefused('storage failure');

    rig.resync(_stale(rig, s3, 'run tests'));

    expect(rig.model.undelivered, isEmpty);
    expect(rig.dismisses, hasLength(1));
    expect(
      _restart({s3: SteerRig.steerRecord('run tests')}).model.undelivered,
      hasLength(1),
    );
  });

  test('Edited returned steer sent', () {
    final (rig, s3, submit) = _resubmitted();
    expect(rig.submits.last['text'], 'run unit tests');

    rig.reply(submit);
    rig.dismissReplied();

    expect(rig.dismissed, [s3]);
    final next = _restart({
      s3: SteerRig.steerRecord('run all tests', dismissed: true),
    });
    expect(next.model.undelivered, isEmpty);
  });

  test('Admission read after command input closed', () {
    final (rig, s3, submit) = _resubmitted();
    expect(rig.ctrlD(), contains(isA<ExitClient>()));
    rig.model.commandInputClosed();

    rig.reply(submit);

    expect(rig.dismisses, isEmpty);
    expect(rig.model.pending.single.admitted, isTrue);
    expect(
      _restart({s3: SteerRig.steerRecord('run all tests')}).model.undelivered,
      hasLength(1),
    );
  });

  test('Edited returned steer refused', () {
    final (rig, s3, submit) = _resubmitted();

    rig.refuse(submit, 'busy: an exchange is running');

    expect(rig.draft, 'run unit tests');
    expect(rig.model.draftIds, {s3});
    expect(rig.dismisses, isEmpty);
  });

  test('Unrelated text after a clear', () {
    final rig = SteerRig()..start('go');
    final s3 = rig.returned('run tests');
    rig.ctrlC();
    expect(rig.dismissed, [s3]);
    rig.end();
    rig.write('other work');
    rig.enter();
    rig.dismissReplied();

    rig.reply(rig.submits.last['id']! as String);

    expect(rig.dismissed, [s3]);
  });

  test('Restored text sent', () {
    final rig = SteerRig()..start('go');
    final s3 = rig.returned('run tests');
    rig.end();
    rig.enter();
    expect(rig.dismisses, isEmpty);

    rig.reply(rig.submits.last['id']! as String);

    expect(rig.dismissed, [s3]);
  });
}
