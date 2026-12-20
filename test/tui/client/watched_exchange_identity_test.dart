/// terminal-client → Watched exchange identity.
library;

import 'package:test/test.dart';

import 'steer_rig.dart';

void main() {
  test('Exchange key reused after a rewind', () {
    const key = 'x-00000012';
    final rig = SteerRig();
    final r1 = rig.start('first', key: key);
    rig.end(key: key);
    expect(rig.submits, hasLength(1));

    // Rewound to turn 11: the old exchange is gone, its request stays.
    rig.resync(
      TreeBuilder()..set('meta/requests/$r1', {
        'type': 'submit',
        'state': 'completed',
        'outcome': {'exchange': key, 'state': 'done'},
      }),
    );
    final r2 = rig.start('second', key: key);
    rig.queue('then lint');

    final tree = TreeBuilder()
      ..set('meta/requests/$r1', {
        'type': 'submit',
        'state': 'completed',
        'outcome': {'exchange': key, 'state': 'done'},
      })
      ..exchange(key, r2, prompt: 'second', state: 'running');
    rig.resync(tree);

    expect(rig.submits, hasLength(2));
    expect(rig.model.queue, ['then lint']);

    rig.end(key: key, id: r2);

    expect(rig.submits, hasLength(3));
    expect(rig.submits.last['text'], 'then lint');
  });
}
