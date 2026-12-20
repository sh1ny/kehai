/// terminal-client → Sends checked against the line limit.
library;

import 'package:kehai/src/tui/model/client_model.dart';
import 'package:test/test.dart';

import 'steer_rig.dart';

void main() {
  test('Queue too large to send', () {
    final rig = SteerRig()..start('go');
    final parts = [
      bytesOf(400 * kib, 'a'),
      bytesOf(400 * kib, 'b'),
      bytesOf(400 * kib, 'c'),
    ];
    parts.forEach(rig.queue);

    rig.end();

    expect(rig.submits, hasLength(1));
    expect(rig.model.queue, isEmpty);
    expect(rig.draft, parts.join('\n\n'));
    expect(rig.notice, Notices.tooLargeToSend);
  });

  test('Escaping makes the queue too large', () {
    final rig = SteerRig()..start('go');
    final text = bytesOf(600 * kib, '\u0001');
    rig.queue(text);

    rig.end();

    expect(rig.submits, hasLength(1));
    expect(rig.draft, text);
    expect(rig.notice, Notices.tooLargeToSend);
  });

  test('Alt+M too large', () {
    final rig = SteerRig()..start('go');
    rig.queue(bytesOf(600 * kib, 'a'));
    rig.write(bytesOf(600 * kib, 'b'));

    rig.altM();

    expect(rig.steers, isEmpty);
    expect(rig.model.queue, [bytesOf(600 * kib, 'a')]);
    expect(rig.draft, bytesOf(600 * kib, 'b'));
    expect(rig.notice, Notices.tooLargeToSend);
  });
}
