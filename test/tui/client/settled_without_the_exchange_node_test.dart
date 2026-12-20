/// terminal-client → Settled without the exchange node.
library;

import 'package:test/test.dart';

import 'steer_rig.dart';

void main() {
  test('Exchange never seen', () {
    final rig = SteerRig();
    rig.write('fix the test');
    rig.enter();
    final r5 = rig.submits.single['id']! as String;
    rig.event(admitted(r5, 'x-00000005'));
    rig.queue('then lint');

    rig.resync(
      TreeBuilder()..set('meta/requests/$r5', {
        'type': 'submit',
        'state': 'completed',
        'outcome': {'exchange': 'x-00000005', 'state': 'cancelled'},
      }),
    );

    expect(rig.submits, hasLength(1));
    expect(rig.model.queue, isEmpty);
    expect(rig.draft, 'then lint');

    rig.enter();

    expect(rig.submits, hasLength(2));
    expect(rig.submits.last['text'], 'then lint');
  });
}
