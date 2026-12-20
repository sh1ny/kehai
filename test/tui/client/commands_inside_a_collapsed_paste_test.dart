/// terminal-client → Commands inside a collapsed paste.
library;

import 'package:kehai/src/tui/model/client_model.dart';
import 'package:test/test.dart';

import 'steer_rig.dart';

String _chip(SteerRig rig) => rig.model.draft.chips.single.label;

/// A running turn with `A` queued and a chip starting `/review` whose first
/// Enter showed the notice.
(SteerRig, String) _reviewBehindA() {
  final rig = SteerRig()..start('go');
  rig.queue('A');
  final paste = twelveLines('/review lib/a.dart');
  rig.paste(paste);
  rig.enter();
  expect(rig.notice, Notices.pasteStarts('review'));
  expect(rig.model.queue, ['A']);
  expect(rig.draft, paste);
  return (rig, paste);
}

void main() {
  test('Pasted workspace command', () {
    final rig = SteerRig();
    final paste = twelveLines('/review lib/a.dart');
    rig.paste(paste);

    rig.enter();

    expect(rig.submits, isEmpty);
    expect(_chip(rig), contains('starts /review'));
    expect(rig.frame().notice, Notices.pasteStarts('review'));

    rig.enter();

    expect(rig.submits.single['text'], paste);
  });

  test('Pasted client command', () {
    final rig = SteerRig();
    rig.paste(twelveLines('/quit'));

    expect(rig.enter(), isNot(contains(isA<ExitClient>())));
    expect(rig.notice, Notices.pasteStarts('quit'));
    rig.frame();

    expect(rig.enter(), contains(isA<ExitClient>()));
  });

  test('Pasted command with a queue', () {
    final (rig, paste) = _reviewBehindA();
    rig.frame();

    rig.enter();

    expect(rig.notice, Notices.sentAlone);
    expect(rig.model.queue, ['A']);
    expect(rig.draft, paste);
  });

  test('Queue sent between the two presses', () {
    final (rig, paste) = _reviewBehindA();
    rig.frame();
    rig.end();
    expect(rig.submits.last['text'], 'A');
    expect(rig.model.queue, isEmpty);

    rig.enter();

    expect(rig.model.queue, [paste]);
    expect(rig.draft, isEmpty);
  });

  test('Resize between the presses', () {
    final rig = SteerRig();
    final paste = twelveLines('/review lib/a.dart');
    rig.paste(paste);
    rig.enter();
    rig.frame();

    rig.resize(60, 12);
    expect(rig.frame().notice, Notices.pasteStarts('review'));
    rig.enter();

    expect(rig.submits.single['text'], paste);
  });

  test('Pasted client command with Alt+M during a turn', () {
    final rig = SteerRig()..start('go');
    rig.paste(twelveLines('/quit'));

    expect(rig.altM(), isNot(contains(isA<ExitClient>())));

    expect(rig.steers, isEmpty);
    expect(rig.notice, Notices.pasteStarts('quit'));
    expect(rig.frame().notice, Notices.pasteStarts('quit'));
    expect(rig.enter(), contains(isA<ExitClient>()));
  });

  test('Pasted effort command with Alt+M during a turn', () {
    final rig = SteerRig()..start('go');
    rig.paste(twelveLines('/effort'));

    rig.altM();

    expect(rig.model.overlay, isNull);
    expect(rig.notice, Notices.pasteStarts('effort'));
    rig.frame();
    rig.enter();
    expect((rig.model.overlay! as CommandOverlay).name, 'effort');
  });

  test('Alt+M twice on a concealed command', () {
    final rig = SteerRig()..start('go');
    rig.paste(twelveLines('/quit'));

    expect(rig.altM(), isNot(contains(isA<ExitClient>())));
    rig.frame();
    expect(rig.altM(), isNot(contains(isA<ExitClient>())));

    expect(rig.steers, isEmpty);
    expect(rig.notice, Notices.pasteStarts('quit'));
    expect(rig.enter(), contains(isA<ExitClient>()));
  });

  test('Typed slash before a chip', () {
    final rig = SteerRig();
    rig.char('/');
    rig.paste(twelveLines('quit'));

    expect(_chip(rig), contains('starts /quit'));
    expect(rig.enter(), isNot(contains(isA<ExitClient>())));
    expect(rig.frame().notice, Notices.pasteStarts('quit'));
    expect(rig.enter(), contains(isA<ExitClient>()));
  });

  test('Name split across a chip', () {
    final rig = SteerRig();
    rig.type('/re');
    rig.paste(twelveLines('view lib/a.dart'));

    expect(_chip(rig), contains('starts /review'));
    rig.enter();
    expect(rig.submits, isEmpty);
    rig.frame();
    rig.enter();
    expect(rig.submits.single['text'], '/re${twelveLines('view lib/a.dart')}');
  });

  test('Split literal slashes', () {
    final rig = SteerRig();
    rig.char('/');
    rig.paste(twelveLines('/review lib/a.dart'));

    expect(rig.draft, startsWith('//review'));
    rig.enter();

    expect(rig.submits.single['text'], '/${twelveLines('/review lib/a.dart')}');
  });

  test('Pasted literal slash text', () {
    final rig = SteerRig();
    final paste = twelveLines('//review lib/a.dart');
    rig.paste(paste);

    expect(_chip(rig), contains('starts //review'));
    rig.enter();

    expect(rig.submits.single['text'], paste);
  });
}
