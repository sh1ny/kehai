/// terminal-client → Awaiting admission.
library;

import 'package:test/test.dart';

import 'steer_rig.dart';

(SteerRig, String) _submittedWithQueue() {
  final rig = SteerRig();
  rig.write('fix the test');
  rig.enter();
  rig.queue('then run it');
  return (rig, rig.submits.single['id']! as String);
}

void main() {
  test('Exchange done before the reply', () {
    final (rig, id) = _submittedWithQueue();

    rig.resync(
      TreeBuilder()..exchange('x-00000001', id, prompt: 'fix the test'),
    );

    expect(rig.submits, hasLength(1));

    rig.event(admitted(id, 'x-00000001'));

    expect(rig.submits, hasLength(2));
    expect(rig.submits.last['text'], 'then run it');
    rig.event(admitted(id, 'x-00000001'));
    expect(rig.submits, hasLength(2));
  });

  test('Refused first submit with a queue', () {
    final (rig, id) = _submittedWithQueue();

    rig.refuse(id, 'busy: an exchange is running');

    expect(rig.draft, 'fix the test\n\nthen run it');
    expect(rig.model.queue, isEmpty);
    expect(rig.submits, hasLength(1));
  });

  test('Exchange ended before admission reply, request still admitted', () {
    final (rig, id) = _submittedWithQueue();
    rig.resync(
      TreeBuilder()
        ..set('body/exchanges/x-00000001', {
          'request': id,
          'prompt': 'fix the test',
          'state': 'done',
          'first': 1,
        })
        ..set('meta/requests/$id', {'type': 'submit', 'state': 'admitted'}),
    );

    rig.event(admitted(id, 'x-00000001'));

    expect(rig.submits, hasLength(1));
    expect(rig.model.queueRows, ['then run it']);

    rig.update('meta/requests/$id', {
      'state': 'completed',
      'outcome': {'exchange': 'x-00000001', 'state': 'done'},
    }, op: 'merge');

    expect(rig.submits, hasLength(2));
    expect(rig.submits.last['text'], 'then run it');
  });
}
