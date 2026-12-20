/// terminal-client → One dismissal in flight.
library;

import 'package:kehai/src/tui/input/events.dart';
import 'package:test/test.dart';

import 'steer_rig.dart';

/// Steers `one`, `two` and `three` dropped back into the draft.
(SteerRig, List<String>) _threeReturned() {
  final rig = SteerRig()..start('go');
  final ids = <String>[];
  for (final text in ['one', 'two', 'three']) {
    rig.write(text);
    rig.altM();
    ids.add(rig.lastSteer);
    rig.reply(rig.lastSteer);
  }
  for (final (i, text) in ['one', 'two', 'three'].indexed) {
    rig.dropped(ids[i], text);
  }
  expect(rig.draft, 'one\n\ntwo\n\nthree');
  expect(rig.model.draftIds, ids.toSet());
  return (rig, ids);
}

SteerRig _restart(Map<String, bool> dismissed) {
  final rig = SteerRig(empty: false);
  final tree = TreeBuilder();
  dismissed.forEach(
    (id, done) => tree.set(
      'meta/requests/$id',
      SteerRig.steerRecord('text', dismissed: done),
    ),
  );
  rig.event(tree.snapshot());
  return rig;
}

void main() {
  test('Held dismissal and 100 more from Alt+U', () {
    final rig = SteerRig(empty: false);
    final tree = TreeBuilder();
    for (var i = 0; i <= 100; i++) {
      tree.set(
        'meta/requests/s$i',
        SteerRig.steerRecord('steer $i', exchange: 'x-00000000', order: i),
      );
    }
    rig.event(tree.snapshot());
    expect(rig.model.undelivered, hasLength(101));
    rig.start('go');

    rig.altU();
    for (var i = 0; i <= 100; i++) {
      rig.press(const KeyEvent(Key.char, char: 'd'));
      expect(rig.model.dismissals, hasLength(1));
    }
    expect(rig.model.overlay, isNull);
    expect(rig.model.undelivered, isEmpty);
    expect(rig.dismissed, ['s0']);
    rig.write('use the fake clock');
    rig.altM();
    rig.esc();

    expect(rig.steers, hasLength(1));
    expect(rig.prompt.interrupts, 1);
    expect(rig.model.dismissals, hasLength(1));
    expect(rig.dismissed, ['s0']);

    for (var i = 1; i <= 100; i++) {
      rig.dismissReplied();
      expect(rig.dismissed, hasLength(i + 1));
      expect(rig.model.dismissals, hasLength(1));
    }
    rig.dismissReplied();
    expect(rig.dismissed, [for (var i = 0; i <= 100; i++) 's$i']);
    expect(rig.model.dismissals, isEmpty);
  });

  test('Cleared draft carrying several returned ids', () {
    final (rig, ids) = _threeReturned();

    rig.ctrlC();

    expect(rig.dismissed, [ids[0]]);
    rig.dismissReplied();
    expect(rig.dismissed, [ids[0], ids[1]]);
    expect(rig.model.dismissals, hasLength(1));
    rig.dismissReplied();
    expect(rig.dismissed, ids);
  });

  test('Command input closes before waiting dismissals are sent', () {
    final (rig, ids) = _threeReturned();
    rig.ctrlC();
    rig.ctrlD();

    rig.model.commandInputClosed();
    rig.dismissReplied();

    expect(rig.dismissed, [ids[0]]);
    expect(rig.model.dismissalsWaiting, isEmpty);
    expect(
      _restart({ids[0]: false, ids[1]: false, ids[2]: false}).model.undelivered,
      hasLength(3),
    );
  });

  test('Dismissal reply while the input reader stops', () {
    final (rig, ids) = _threeReturned();
    rig.ctrlC();
    rig.ctrlD();

    rig.dismissReplied();
    expect(rig.dismissed, [ids[0], ids[1]]);
    rig.model.commandInputClosed();
    rig.dismissReplied();

    expect(rig.dismissed, [ids[0], ids[1]]);
    final next = _restart({ids[0]: true, ids[1]: true, ids[2]: false});
    expect([for (final u in next.model.undelivered) u.id], [ids[2]]);
  });
}
