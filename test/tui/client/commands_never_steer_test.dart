/// terminal-client → Commands never steer.
library;

import 'package:kehai/src/tui/model/client_model.dart';
import 'package:test/test.dart';

import 'steer_rig.dart';

void main() {
  test('Queued command cannot steer', () {
    final rig = SteerRig()..start('go');
    rig.queue('/review lib/a.dart');

    rig.altM();

    expect(rig.steers, isEmpty);
    expect(rig.model.queue, ['/review lib/a.dart']);
    expect(rig.notice, Notices.cannotSteer);

    rig.end();

    expect(rig.submits, hasLength(2));
    expect(rig.submits.last['text'], '/review lib/a.dart');
  });

  test('Command cannot steer', () {
    final rig = SteerRig()..start('go');
    rig.write('/review lib/a.dart');

    rig.altM();

    expect(rig.prompt.commands, hasLength(1));
    expect(rig.draft, '/review lib/a.dart');
    expect(rig.notice, Notices.cannotSteer);
  });
}
