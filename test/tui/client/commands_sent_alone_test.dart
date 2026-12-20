/// terminal-client → Commands sent alone.
library;

import 'package:kehai/src/tui/model/client_model.dart';
import 'package:test/test.dart';

import 'steer_rig.dart';

void main() {
  test('Client command with Alt+M', () {
    final rig = SteerRig()..start('go');
    rig.queue('also run analyze');
    rig.write('/effort');

    rig.altM();

    expect(rig.model.overlay, isA<CommandOverlay>());
    expect((rig.model.overlay! as CommandOverlay).name, 'effort');
    expect(rig.steers, isEmpty);
    expect(rig.model.queue, ['also run analyze']);
  });

  test('Client command with a queue', () {
    final rig = SteerRig()..start('go');
    rig.queue('also run analyze');
    rig.write('/effort');

    rig.enter();

    expect((rig.model.overlay! as CommandOverlay).name, 'effort');
    expect(rig.notice, isNull);
    expect(rig.model.queue, ['also run analyze']);
  });

  test('Alt+Up onto a nonempty draft', () {
    final rig = SteerRig()..start('go');
    rig.queue('a');
    rig.queue('b');
    rig.write('c');

    rig.altUp();

    expect(rig.draft, 'b\n\nc');
    expect(rig.model.queue, ['a']);
  });

  test('Alt+Up with a queued command', () {
    final rig = SteerRig()..start('go');
    rig.queue('/review lib/a.dart');
    rig.write('Do not modify files.');

    rig.altUp();

    expect(rig.model.queue, ['/review lib/a.dart']);
    expect(rig.draft, 'Do not modify files.');
    expect(rig.notice, Notices.keptAlone);
  });

  test('Alt+Up onto a command draft', () {
    final rig = SteerRig()..start('go');
    rig.queue('fix it');
    rig.write('/review lib/a.dart');

    rig.altUp();

    expect(rig.model.queue, ['fix it']);
    expect(rig.draft, '/review lib/a.dart');
    expect(rig.notice, Notices.keptAlone);
  });

  test('Alt+Up onto an escaped slash draft', () {
    final rig = SteerRig()..start('go');
    rig.queue('fix it');
    rig.write('//tmp is full');

    rig.altUp();

    expect(rig.draft, 'fix it\n\n/tmp is full');
    expect(rig.model.budgetUsed, 'fix it\n\n/tmp is full'.length);
    rig.end();
    expect(rig.submits, hasLength(1));

    rig.enter();

    expect(rig.submits, hasLength(2));
    expect(rig.submits.last['text'], 'fix it\n\n/tmp is full');
  });

  test('Text after a queued command', () {
    final rig = SteerRig()..start('go');
    rig.queue('/review lib/a.dart');
    rig.write('Do not modify files.');

    rig.enter();

    expect(rig.notice, Notices.sentAlone);
    expect(rig.draft, 'Do not modify files.');
    expect(rig.model.queue, ['/review lib/a.dart']);
  });

  test('Command after queued text', () {
    final rig = SteerRig()..start('go');
    rig.queue('fix the test');
    rig.write('/review lib/a.dart');

    rig.enter();

    expect(rig.notice, Notices.sentAlone);
    expect(rig.draft, '/review lib/a.dart');
    rig.end();
    expect(rig.submits.last['text'], 'fix the test');
  });

  test('Command alone in the queue', () {
    final rig = SteerRig()..start('go');
    rig.queue('/review lib/a.dart');

    rig.end();

    expect(rig.submits, hasLength(2));
    expect(rig.submits.last['text'], '/review lib/a.dart');
  });

  test('Escaped literal slash later', () {
    final rig = SteerRig()..start('go');
    rig.queue('fix it');
    rig.queue('//tmp is full');

    rig.end();

    expect(rig.submits.last['text'], 'fix it\n\n/tmp is full');
  });
}
