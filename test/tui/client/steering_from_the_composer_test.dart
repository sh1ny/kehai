/// terminal-client → Steering from the composer.
library;

import 'package:kehai/src/tui/model/client_model.dart';
import 'package:test/test.dart';

import 'steer_rig.dart';

void main() {
  test('Alt+M while a queue waits is not a transfer', () {
    final rig = SteerRig()..start('go');
    rig.queue('a');
    rig.select();
    rig.end();
    expect(rig.model.dispatchPending, isTrue);
    final commands = rig.prompt.commands.length;
    rig.write('b');

    rig.altM();

    expect(rig.prompt.commands, hasLength(commands));
    expect(rig.model.queue, ['a', 'b']);

    // Idle with a selection outstanding, Alt+M acts as Enter: no steer.
    final idle = SteerRig()..select();
    idle.write('c');
    idle.altM();
    expect(idle.steers, isEmpty);
  });

  test('Alt+M while awaiting admission', () {
    final rig = SteerRig();
    rig.write('fix the test');
    rig.enter();
    rig.queue('a');
    rig.write('b');
    final commands = rig.prompt.commands.length;

    rig.altM();

    expect(rig.prompt.commands, hasLength(commands));
    expect(rig.model.queue, ['a']);
    expect(rig.draft, 'b');
    expect(rig.notice, Notices.steeringOpens);
  });

  test('Steer now', () {
    final rig = SteerRig()..start('go');
    rig.queue('use the fake clock');

    rig.altM();

    final steer = rig.steers.single;
    expect(steer['text'], 'use the fake clock');
    expect(steer['exchange'], 'x-00000001');
    expect(rig.model.queue, isEmpty);
    expect(rig.model.queueRows, ['steering · use the fake clock']);

    rig.reply(rig.lastSteer);
    expect(rig.model.queueRows.single, startsWith('steering'));
    rig.delivered(rig.lastSteer, 'use the fake clock', 's-00000003');
    expect(rig.model.queueRows, isEmpty);
  });

  test('Steer refused', () {
    final rig = SteerRig()..start('go');
    rig.write('use the fake clock');
    rig.altM();
    rig.write('more');

    rig.refuse(rig.lastSteer, 'idle: no exchange is running');

    expect(rig.draft, 'use the fake clock\n\nmore');
  });

  test('Two dropped steers', () {
    final rig = SteerRig()..start('go');
    rig.write('first');
    rig.altM();
    final first = rig.lastSteer;
    rig.write('second');
    rig.altM();
    final second = rig.lastSteer;
    rig
      ..reply(first)
      ..reply(second);

    rig.dropped(second, 'second');
    rig.dropped(first, 'first');

    expect(rig.draft, startsWith('first\n\nsecond'));
  });

  test('Steer dropped', () {
    final rig = SteerRig()..start('go');
    rig.write('use the fake clock');
    rig.altM();
    final id = rig.lastSteer;
    rig.reply(id);

    rig.dropped(id, 'use the fake clock', reason: 'cancelled');

    expect(rig.draft, 'use the fake clock');
    expect(rig.notice, Notices.notDelivered('cancelled'));
    expect(rig.dismisses, isEmpty);
  });
}
