/// terminal-client → Returned commands never take arguments.
library;

import 'package:kehai/src/tui/model/client_model.dart';
import 'package:test/test.dart';

import 'steer_rig.dart';

void main() {
  test('Interrupted queue with a command', () {
    final rig = SteerRig()..start('go');
    rig.queue('/review lib/a.dart');
    rig.write('Do not modify files.');

    rig.esc();
    rig.prompt.interruptReplied();
    rig.end(state: 'cancelled');

    expect(rig.draft, '//review lib/a.dart\n\nDo not modify files.');
    expect(rig.notice, Notices.keptAsText);
    rig.enter();
    expect(
      rig.submits.last['text'],
      '//review lib/a.dart\n\nDo not modify files.',
    );
  });

  test('Refused command submit with a queue', () {
    final rig = SteerRig();
    rig.write('/review lib/a.dart');
    rig.enter();
    final id = rig.submits.single['id']! as String;
    rig.queue('fix the test');

    rig.refuse(id, 'busy: an exchange is running');

    expect(rig.draft, '//review lib/a.dart\n\nfix the test');
    expect(rig.notice, Notices.keptAsText);
  });

  test('Refused deferred dispatch of a command', () {
    final rig = SteerRig()..start('go');
    rig.queue('/review lib/a.dart');
    rig.select();
    rig.end();
    rig.write('also check b');

    rig.selectRefused('unknown model');

    expect(rig.draft, '//review lib/a.dart\n\nalso check b');
    expect(rig.notice, Notices.keptAsText);
  });

  test('Command returned into an empty draft', () {
    final rig = SteerRig()..start('go');
    rig.queue('/review lib/a.dart');

    rig.esc();
    rig.end(state: 'cancelled');

    expect(rig.draft, '/review lib/a.dart');
    rig.enter();
    expect(rig.submits.last['text'], '/review lib/a.dart');
  });
}
