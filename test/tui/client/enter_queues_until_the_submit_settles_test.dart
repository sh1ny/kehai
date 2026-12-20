/// terminal-client → Enter queues until the submit settles.
library;

import 'package:test/test.dart';

import 'steer_rig.dart';

/// Submits `fix the test` and has its reply admit exchange K.
(SteerRig, String) _admittedNotShown() {
  final rig = SteerRig();
  rig.write('fix the test');
  rig.enter();
  final id = rig.submits.single['id']! as String;
  rig.event(admitted(id, 'x-00000001'));
  rig.turn = id;
  return (rig, id);
}

void main() {
  test('Enter after admission before the exchange update', () {
    final (rig, id) = _admittedNotShown();
    final commands = rig.prompt.commands.length;

    rig.queue('then lint');

    expect(rig.prompt.commands, hasLength(commands));
    expect(rig.model.queue, ['then lint']);

    for (final e in exchangeStarts('x-00000001', id, 'fix the test')) {
      rig.event(e);
    }
    expect(rig.submits, hasLength(1));
    rig.end();

    expect(rig.submits, hasLength(2));
    expect(rig.submits.last['text'], 'then lint');
  });

  test('Settled by a snapshot before the exchange shows', () {
    final (rig, id) = _admittedNotShown();
    rig.queue('then lint');
    expect(rig.submits, hasLength(1));

    rig.resync(
      TreeBuilder()..exchange('x-00000001', id, prompt: 'fix the test'),
    );

    expect(rig.submits, hasLength(2));
    expect(rig.submits.last['text'], 'then lint');
  });

  test('Snapshot after admission shows only the exchange end', () {
    final (rig, id) = _admittedNotShown();
    rig.queue('then lint');
    final tree = TreeBuilder()
      ..set('body/exchanges/x-00000001', {
        'request': id,
        'prompt': 'fix the test',
        'state': 'done',
        'first': 1,
      })
      ..set('meta/requests/$id', {'type': 'submit', 'state': 'admitted'});

    rig.resync(tree);

    expect(rig.submits, hasLength(1));
    expect(rig.model.queue, ['then lint']);

    rig.update('meta/requests/$id', {
      'state': 'completed',
      'outcome': {'exchange': 'x-00000001', 'state': 'done'},
    }, op: 'merge');

    expect(rig.submits, hasLength(2));
    expect(rig.submits.last['text'], 'then lint');
  });
}
