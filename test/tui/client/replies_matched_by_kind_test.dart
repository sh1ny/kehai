/// terminal-client → Replies matched by kind.
library;

import 'package:kehai/src/tui/model/client_model.dart' show Notices;
import 'package:test/test.dart';

import '../../tui/input/composer_support.dart' show exchangeEnds, update;
import 'prompt_rig.dart';

/// A read or dismiss id: `c`, the run's 16 hex digits, `-`, a counter.
final _commandId = RegExp(r'^c([0-9a-f]{16})-[0-9]+$');

/// A running exchange whose step holds the cards [handles].
Map<String, Object?> _cards(List<String> handles) => treeOf(
  steps: {
    stepKey(2): step(
      state: 'running',
      output: [for (final h in handles) callEntry('c-$h')],
    ),
  },
  calls: {
    for (final h in handles)
      'c-$h': call(input: {'command': h}, summary: '$h done', handle: h),
  },
);

List<String> _lines(String name, int count) => [
  for (var i = 1; i <= count; i++) '$name line $i',
];

/// Opens a session-grant prompt and sends `allow-session` for it.
void _answerSession(PromptRig rig) {
  rig.bash('call-1', ['dart', 'test', 'a.dart']);
  rig.down();
  rig.arm();
  rig.enter();
  expect(rig.answers.single, {
    'type': 'answer',
    'key': 'call-1',
    'text': 'allow-session',
    'prefix': 2,
  });
}

void main() {
  test('Refused grant answer during reads', () {
    final rig = PromptRig(columns: 100, rows: 40);
    rig.tree.snapshot(_cards(['one', 'two']), turn: 3);
    expect(rig.tree.open, hasLength(2));
    _answerSession(rig);

    rig.answerRefused('malformed scope: prefix shorter than proposed');
    expect(rig.model.notice, 'malformed scope: prefix shorter than proposed');
    expect(rig.model.prompts.active?.key, 'call-1');
    expect(rig.model.answerInFlight, isFalse);
    expect(rig.model.loader.inFlight, 2);

    final [one, two] = rig.tree.open;
    rig.tree.reply(one, _lines('one', 3));
    rig.tree.reply(two, _lines('two', 3));
    expect(rig.model.loader.inFlight, 0);
    expect(
      rig.tree.text,
      allOf(contains('one line 3'), contains('two line 3')),
    );
  });

  test('Accepted answer during reads', () {
    final rig = PromptRig(columns: 100, rows: 40);
    rig.tree.snapshot(_cards(['one']), turn: 3);
    _answerSession(rig);

    rig.answerAccepted('call-1');
    expect(rig.model.prompts.active, isNull);
    expect(rig.model.answerInFlight, isFalse);
    expect(rig.model.loader.inFlight, 1);
    rig.tree.reply(rig.tree.open.single, _lines('one', 2));
    expect(rig.tree.text, contains('one line 2'));
  });

  test('Refused selection during reads', () {
    final rig = PromptRig(columns: 100, rows: 40);
    final model = rig.model;
    rig.tree.snapshot(_cards(['one', 'two']), turn: 3);
    model.draft.replace('first');
    rig.enter();
    final submit = rig.sent('submit').single['id']! as String;
    rig.event({
      'type': 'reply',
      'to': submit,
      'ok': true,
      'state': 'admitted',
      'exchange': 'x-00000002',
    });
    model.draft.replace('waiting');
    rig.enter();
    expect(model.queue, ['waiting']);
    rig.tree.take(model.select(effort: 'high'));
    rig.event(update('meta/requests/$submit', {'type': 'submit'}));
    for (final e in exchangeEnds('x-00000002', submit)) {
      rig.event(e);
    }
    expect(model.dispatchPending, isTrue);

    rig.event({'type': 'error', 'message': 'invalid JSON'});
    expect(model.dispatchPending, isTrue);
    expect(model.queue, ['waiting']);

    rig.event({
      'type': 'error',
      'to': 'select',
      'message': 'busy: an exchange is running',
    });
    expect(model.notice, Notices.queueReturned);
    expect(model.dispatchPending, isFalse);
    expect(model.queue, isEmpty);
    expect(model.draft.text, 'waiting');
    expect(rig.sent('submit'), hasLength(1));
    expect(model.loader.inFlight, 2);
  });

  test('Interrupt failure', () {
    final rig = PromptRig();
    rig.runTurn();
    rig.esc();
    expect(rig.interrupts, 1);

    rig.interruptFailed('interrupt failed: StateError');
    expect(rig.model.notice, 'interrupt failed: StateError');
    expect(rig.model.interruptInFlight, isFalse);

    rig.tree.snapshot(treeOf(exchangeState: 'completed'));
    rig.tree.snapshot(
      treeOf(
        exchanges: {
          'x-00000001': {
            'request': 'r0',
            'prompt': 'go',
            'state': 'completed',
            'first': 1,
          },
          'x-00000002': {
            'request': 'r1',
            'prompt': 'again',
            'state': 'running',
            'first': 5,
          },
        },
      ),
    );
    rig.esc();
    expect(rig.interrupts, 2);
  });

  test('Generated read ids', () {
    final first = PromptRig(columns: 100, rows: 40);
    first.tree.snapshot(_cards(['one', 'two', 'three']), turn: 3);
    final second = PromptRig(columns: 100, rows: 40);
    second.tree.snapshot(_cards(['four', 'five']), turn: 3);
    final ids = [
      for (final read in [...first.tree.reads, ...second.tree.reads])
        read['id']! as String,
    ];
    expect(ids, hasLength(5));
    for (final id in ids) {
      expect(id, matches(_commandId));
    }
    final tokens = [for (final id in ids) _commandId.firstMatch(id)![1]];
    expect(tokens.take(3).toSet(), hasLength(1));
    expect(ids.toSet(), hasLength(5));
  });

  test('Dismiss id never a command name', () {
    final rig = PromptRig();
    rig.runTurn();
    rig.esc();
    expect(rig.interrupts, 1);
    rig.tree.take(rig.model.dismiss('s3'));
    final dismiss = rig.sent('dismiss').single;
    expect(dismiss['id'], allOf(matches(_commandId), isNot('interrupt')));
    expect(dismiss['request'], 's3');

    rig.event({'type': 'reply', 'to': dismiss['id'], 'ok': true});
    expect(rig.model.dismissals, isEmpty);
    expect(rig.model.interruptInFlight, isTrue);
    rig.interruptReplied();
    expect(rig.model.interruptInFlight, isFalse);

    // A dismiss in flight never holds an interrupt back.
    rig.tree.take(rig.model.dismiss('s4'));
    rig.esc();
    expect(rig.interrupts, 2);
    expect(rig.model.dismissals.values, ['s4']);
  });
}
