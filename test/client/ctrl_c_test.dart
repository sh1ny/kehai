/// line-client → Ctrl-C: characterization of a known gap that the line
/// client keeps unchanged.
library;

import 'package:test/test.dart';

import '../support/client_support.dart';

void main() {
  test('Interrupt across exchanges', () async {
    final rig = clientRig();
    await rig.start();
    rig.type('exchange A');
    await rig.settle();
    final a = rig.engine.sentOfType('submit').single['id']! as String;

    await rig.ctrlC();
    expect(rig.engine.sentOfType('interrupt'), hasLength(1));
    // A ends before its interrupt's reply arrives.
    await rig.update('meta/requests/$a', 'merge', {'state': 'completed'});
    expect(rig.out.text, endsWith('> '));

    rig.type('exchange B');
    await rig.settle();
    expect(rig.engine.sentOfType('submit'), hasLength(2));
    await rig.ctrlC();

    expect(rig.engine.sentOfType('interrupt'), hasLength(2));
    expect(rig.out.lines.where((l) => l == 'interrupting…'), hasLength(2));

    final before = rig.out.text;
    await rig.emit({'type': 'reply', 'to': 'interrupt', 'ok': true});
    await rig.emit({'type': 'reply', 'to': 'interrupt', 'ok': true});
    expect(rig.out.text, before, reason: 'interrupt replies print nothing');

    // B still runs: input is refused as busy and no third submit is sent.
    rig.type('more');
    await rig.settle();
    expect(rig.out.text, contains('busy: wait for the reply or press Ctrl-C'));
    expect(rig.engine.sentOfType('submit'), hasLength(2));
  });
}
