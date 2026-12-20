/// terminal-client → Returned steer text stays literal.
library;

import 'package:kehai/src/tui/model/client_model.dart';
import 'package:test/test.dart';

import 'steer_rig.dart';

const _limit = 4194304;

/// The rest of the budget, in a draft starting `notes`, after [used]
/// bytes and one separator.
String _notes(int used) => 'notes${bytesOf(_limit - used - 2 - 5)}';

void main() {
  test('Refused steer that reads like a command', () {
    final rig = SteerRig()..start('go');
    rig.write('//review lib/a.dart');
    rig.altM();
    expect(rig.steers.single['text'], '/review lib/a.dart');

    rig.refuse(rig.lastSteer, 'idle: no exchange is running');

    expect(rig.draft, '//review lib/a.dart');
    rig.end();
    rig.enter();
    // The engine strips the escape: the model reads the literal text.
    expect(rig.submits.last['text'], '//review lib/a.dart');
  });

  test('Return at the exact budget limit', () {
    final rig = SteerRig()..start('go');
    rig.write('//review');
    rig.altM();
    expect(rig.model.budgetUsed, 8);
    final notes = _notes(8);
    rig.write(notes);
    expect(rig.model.budgetUsed, _limit);

    rig.refuse(rig.lastSteer, 'idle: no exchange is running');

    expect(rig.draft, '//review\n\n$notes');
    expect(rig.model.budgetUsed, _limit);
  });

  test('Enter on a command that fills the budget', () {
    final rig = SteerRig()..start('go');
    const command = '/review lib/a.dart';
    rig.pad(_limit - 2 - command.length);
    rig.write(command);
    expect(rig.model.budgetUsed, _limit);

    rig.enter();

    expect(rig.model.queue, isEmpty);
    expect(rig.draft, command);
    expect(rig.notice, Notices.draftLimit);
  });

  test('Literal steer at the exact limit', () {
    final rig = SteerRig()..start('go');
    rig.pad(_limit - 2 - 8);
    final steers = rig.steers.length;
    rig.write('//review');
    expect(rig.model.budgetUsed, _limit);

    rig.altM();

    expect(rig.steers, hasLength(steers + 1));
    expect(rig.steers.last['text'], '/review');
    expect(rig.model.budgetUsed, _limit);

    rig.refuse(rig.lastSteer, 'idle: no exchange is running');

    expect(rig.draft, '//review');
    expect(rig.model.budgetUsed, _limit);
  });

  test('Interrupt at the exact limit with a queued command', () {
    final rig = SteerRig()..start('go');
    rig.queue('/review lib/a.dart');
    // The queued command holds its 18 bytes and the slash it would get.
    expect(rig.model.budgetUsed, 19);
    final notes = _notes(19);
    rig.write(notes);
    expect(rig.model.budgetUsed, _limit);

    rig.esc();
    rig.prompt.interruptReplied();
    rig.end(state: 'cancelled');

    expect(rig.draft, '//review lib/a.dart\n\n$notes');
    expect(rig.model.budgetUsed, _limit);
  });

  test('Deferred refusal at the exact limit', () {
    final rig = SteerRig()..start('go');
    rig.queue('/review lib/a.dart');
    rig.select();
    rig.end();
    expect(rig.model.dispatchPending, isTrue);
    final notes = _notes(19);
    rig.write(notes);
    expect(rig.model.budgetUsed, _limit);

    rig.selectRefused('unknown model');

    expect(rig.draft, '//review lib/a.dart\n\n$notes');
    expect(rig.model.budgetUsed, lessThanOrEqualTo(_limit));
  });

  test('Deferred refusal into an empty draft at the limit', () {
    final rig = SteerRig()..start('go');
    rig.queue('/review lib/a.dart');
    rig.select();
    rig.end();
    rig.write(bytesOf(_limit - 19 - 2));
    rig.ctrlC();
    expect(rig.draft, isEmpty);
    expect(rig.model.clearedDraft, isNotNull);

    rig.selectRefused('unknown model');

    expect(rig.draft, '/review lib/a.dart');
    expect(rig.model.budgetUsed, lessThanOrEqualTo(_limit));
  });

  test('Admitted steer dropped at the exact limit', () {
    final rig = SteerRig()..start('go');
    rig.write('//review');
    rig.altM();
    final id = rig.lastSteer;
    rig.reply(id);
    final notes = _notes(8);
    rig.write(notes);
    expect(rig.model.budgetUsed, _limit);

    rig.dropped(id, '/review');

    expect(rig.draft, '//review\n\n$notes');
    expect(rig.model.budgetUsed, _limit);
  });

  test('Restored ahead of a command draft', () {
    final rig = SteerRig(empty: false);
    rig.event(
      (TreeBuilder()
            ..set('meta/requests/s5', SteerRig.steerRecord('/tmp is full')))
          .snapshot(),
    );
    rig.write('/review lib/b.dart');

    rig.altU();
    rig.enter();

    expect(rig.draft, '//tmp is full\n\n/review lib/b.dart');
    rig.esc();
    rig.enter();
    expect(rig.submits.single['text'], '//tmp is full\n\n/review lib/b.dart');
  });
}
