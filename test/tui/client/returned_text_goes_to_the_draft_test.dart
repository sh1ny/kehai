/// terminal-client → Returned text goes to the draft.
library;

import 'package:kehai/src/tui/model/client_model.dart';
import 'package:test/test.dart';

import 'steer_rig.dart';

/// Queue `a`, draft `b`, Alt+M, then `c` queued.
SteerRig _steeredThenQueued() {
  final rig = SteerRig()..start('go');
  rig.queue('a');
  rig.write('b');
  rig.altM();
  expect(rig.steers.single['text'], 'a\n\nb');
  rig.queue('c');
  return rig;
}

/// Sends steers [texts], each admitted; returns their ids.
List<String> _admitted(SteerRig rig, List<String> texts) => [
  for (final text in texts) _steer(rig, text),
];

String _steer(SteerRig rig, String text) {
  rig.write(text);
  rig.altM();
  final id = rig.lastSteer;
  rig.reply(id);
  return id;
}

void main() {
  test('Steer refused just before a done end', () {
    final rig = _steeredThenQueued();
    final steer = rig.lastSteer;

    rig.refuse(steer, 'idle: no exchange is running');
    rig.end();

    expect(rig.submits, hasLength(2));
    expect(rig.submits.last['text'], 'c');
    expect(rig.draft, 'a\n\nb');
  });

  test("Done end before the steer's refusal", () {
    final rig = _steeredThenQueued();
    final steer = rig.lastSteer;

    rig.end();
    expect(rig.submits.last['text'], 'c');
    rig.refuse(steer, 'idle: no exchange is running');

    expect(rig.submits, hasLength(2));
    expect(rig.draft, 'a\n\nb');
  });

  test('Refusal and end found in a snapshot', () {
    final rig = _steeredThenQueued();
    final steer = rig.lastSteer;

    rig.refuse(steer, 'idle: no exchange is running');
    rig.resync(TreeBuilder()..exchange('x-00000001', rig.turn, prompt: 'go'));

    expect(rig.submits, hasLength(2));
    expect(rig.submits.last['text'], 'c');
    expect(rig.draft, 'a\n\nb');
  });

  test('Refusal after the end', () {
    final rig = SteerRig()..start('go');
    rig.write('s');
    rig.altM();
    final steer = rig.lastSteer;
    rig.queue('q');
    rig.end();
    expect(rig.submits.last['text'], 'q');

    rig.refuse(steer, 'idle: no exchange is running');

    expect(rig.draft, 's');
    expect(rig.submits, hasLength(2));
  });

  test('Drop found in a snapshot', () {
    final rig = SteerRig()..start('go');
    final id = _steer(rig, 's');
    rig.queue('q');
    final tree = runningTree(rig.turn)
      ..set(
        'meta/requests/$id',
        SteerRig.steerRecord(
          's',
          request: rig.turn,
          reason: 'dropped: cancelled',
        ),
      );

    rig.resync(tree);
    rig.resync(tree);

    expect(rig.draft, 's');
    expect(rig.model.queue, ['q']);
  });

  test('Steer refused because the queue is full', () {
    final rig = SteerRig()..start('go');
    rig.write('s');
    rig.altM();
    final steer = rig.lastSteer;
    rig.queue('q');

    rig.refuse(steer, Notices.tooManySteers);
    rig.end();

    expect(rig.draft, 's');
    expect(rig.submits.last['text'], 'q');
    expect(rig.submits, hasLength(2));
  });

  test('Drops in send order', () {
    final rig = SteerRig()..start('go');
    final [first, second] = _admitted(rig, ['first', 'second']);

    rig.dropped(first, 'first');
    rig.dropped(second, 'second');

    expect(rig.draft, 'first\n\nsecond');
    expect(rig.model.draftIds, {first, second});
  });

  test('Return after editing an earlier return', () {
    final rig = SteerRig()..start('go');
    final [first, second] = _admitted(rig, ['first', 'second']);
    rig.dropped(first, 'first');
    rig.write('revised instruction');

    rig.dropped(second, 'second');

    expect(rig.draft, 'second\n\nrevised instruction');
    expect(rig.model.draftIds, {first, second});
  });

  test('Escaped steer dropped after an earlier one', () {
    final rig = SteerRig()..start('go');
    final [first, review] = _admitted(rig, ['first', '//review']);
    expect(rig.steers.last['text'], '/review');

    rig.dropped(first, 'first');
    rig.dropped(review, '/review');

    expect(rig.draft, 'first\n\n/review');
    expect(rig.model.budgetUsed, 'first\n\n/review'.length);
    expect(rig.model.draftIds, {first, review});
    rig.end();
    rig.enter();
    expect(rig.submits.last['text'], 'first\n\n/review');
  });

  test('Escaped steer dropped before an earlier one', () {
    final rig = SteerRig()..start('go');
    final [first, review] = _admitted(rig, ['first', '//review']);

    rig.dropped(review, '/review');
    expect(rig.draft, '//review');
    rig.dropped(first, 'first');

    expect(rig.draft, 'first\n\n/review');
    expect(rig.model.budgetUsed, 'first\n\n/review'.length);
    expect(rig.model.draftIds, {first, review});
    rig.end();
    rig.enter();
    expect(rig.submits.last['text'], 'first\n\n/review');
  });

  test('Edited escape behind a later return', () {
    final rig = SteerRig()..start('go');
    final [first, second] = _admitted(rig, ['first', 'second']);
    rig.dropped(first, 'first');
    rig.write('//quit');
    rig.dropped(second, 'second');
    expect(rig.draft, 'second\n\n/quit');
    rig.end();

    final effects = rig.enter();

    expect(effects, isNot(contains(isA<ExitClient>())));
    final submit = rig.submits.last;
    expect(submit['text'], 'second\n\n/quit');
    rig.reply(submit['id']! as String);
    expect(rig.dismissed, [first]);
    rig.dismissReplied();
    expect(rig.dismissed, [first, second]);
  });
}
