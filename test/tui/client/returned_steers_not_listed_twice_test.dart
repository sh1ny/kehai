/// terminal-client → Returned steers not listed twice.
library;

import 'package:test/test.dart';

import 'steer_rig.dart';

TreeBuilder _stale(SteerRig rig, String id, String text) =>
    runningTree(rig.turn)
      ..set('meta/requests/$id', SteerRig.steerRecord(text, request: rig.turn));

void main() {
  test('Resync after the return', () {
    final rig = SteerRig()..start('go');
    final s3 = rig.returned('run tests');

    rig.resync(_stale(rig, s3, 'run tests'));

    expect(rig.model.undelivered, isEmpty);
    expect(rig.model.statusText, isNot(contains('undelivered')));
  });

  test('Draft cleared', () {
    final rig = SteerRig()..start('go');
    final s3 = rig.returned('run tests');

    rig.ctrlC();

    expect(rig.dismissed, [s3]);
    rig.resync(_stale(rig, s3, 'run tests'));
    expect(rig.model.undelivered, isEmpty);
  });

  test('Resync after queueing a returned steer', () {
    final rig = SteerRig()..start('go');
    final s3 = rig.returned('run tests');
    rig.enter();
    expect(rig.model.queue, ['run tests']);

    rig.resync(_stale(rig, s3, 'run tests'));

    expect(rig.model.queue, ['run tests']);
    expect(rig.model.undelivered, isEmpty);
    expect(rig.dismisses, isEmpty);
  });

  test("Resync while a returned steer's resubmission awaits admission", () {
    final rig = SteerRig()..start('go');
    final s3 = rig.returned('run tests');
    rig.end();
    rig.enter();
    final submit = rig.submits.last['id']! as String;

    rig.resync(
      TreeBuilder()
        ..set('meta/requests/$s3', SteerRig.steerRecord('run tests')),
    );
    expect(rig.model.undelivered, isEmpty);
    rig.refuse(submit, 'busy: an exchange is running');

    expect(rig.model.undelivered, isEmpty);
    expect(rig.draft, 'run tests');
    expect(rig.model.draftIds, {s3});
    expect(rig.dismisses, isEmpty);
  });
}
