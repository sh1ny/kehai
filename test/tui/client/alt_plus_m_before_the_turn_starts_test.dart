/// terminal-client → Alt+M before the turn starts.
library;

import 'package:kehai/src/tui/model/client_model.dart';
import 'package:test/test.dart';

import 'steer_rig.dart';

/// A turn ends with `next` queued, so `next` goes out and awaits
/// admission; then an admitted steer of that turn is dropped and the draft,
/// carrying its id, is edited to `/help`.
(SteerRig, String, String) _helpWhileAwaiting() {
  final rig = SteerRig()..start('go');
  rig.write('run tests');
  rig.altM();
  final id = rig.lastSteer;
  rig.reply(id);
  rig.queue('next');
  rig.end();
  expect(rig.submits.last['text'], 'next');
  rig.dropped(id, 'run tests');
  expect(rig.model.draftIds, {id});
  rig.write('/help');
  return (rig, id, rig.submits.last['id']! as String);
}

void main() {
  test('Alt+M before the reply', () {
    final rig = SteerRig();
    rig.write('fix the test');
    rig.enter();
    rig.queue('then lint');
    rig.write('use the fake clock');

    rig.altM();

    expect(rig.steers, isEmpty);
    expect(rig.model.queue, ['then lint']);
    expect(rig.draft, 'use the fake clock');
    expect(rig.notice, Notices.steeringOpens);
  });

  test('Reply before the exchange update', () {
    final rig = SteerRig();
    rig.write('fix the test');
    rig.enter();
    final id = rig.submits.single['id']! as String;
    rig.event(admitted(id, 'x-00000015'));
    rig.write('use the fake clock');

    rig.altM();

    expect(rig.steers, isEmpty);
    expect(rig.notice, Notices.steeringOpens);

    for (final e in exchangeStarts('x-00000015', id, 'fix the test')) {
      rig.event(e);
    }
    rig.altM();

    expect(rig.steers, hasLength(1));
    expect(rig.steers.single['exchange'], 'x-00000015');
  });

  test('Client command on Alt+M while awaiting admission', () {
    final (rig, s3, submit) = _helpWhileAwaiting();
    final commands = rig.prompt.commands.length;

    rig.altM();

    expect(rig.model.overlay, isA<HelpOverlay>());
    expect(rig.draft, isEmpty);
    expect(rig.dismissed, [s3]);
    expect(rig.prompt.commands, hasLength(commands + 1));
    expect(rig.model.pending.single.id, submit);
    expect(rig.model.pending.single.admitted, isFalse);
  });

  test('Client command on Alt+M before the exchange shows', () {
    final (rig, s4, submit) = _helpWhileAwaiting();
    rig.event(admitted(submit, 'x-00000002'));
    final commands = rig.prompt.commands.length;

    rig.altM();

    expect(rig.model.overlay, isA<HelpOverlay>());
    expect(rig.draft, isEmpty);
    expect(rig.dismissed, [s4]);
    expect(rig.prompt.commands, hasLength(commands + 1));
    expect(rig.model.pending.single.admitted, isTrue);
    expect(rig.submits, hasLength(2));
    expect(rig.steers, hasLength(1));
  });
}
