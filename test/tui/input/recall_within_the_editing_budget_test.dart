// terminal-input → Recall within the editing budget.
import 'package:kehai/src/tui/model/client_model.dart';
import 'package:test/test.dart';

import 'composer_support.dart';

/// A resumed session whose one exchange ran `/review` with [args].
ClientModel _reviewed(String args) {
  final tree = TreeBuilder()
    ..exchange(
      'x-00000001',
      'r1',
      prompt: 'expanded review',
      command: {
        'name': 'review',
        'args': args,
        'source': 'user',
        'sha256': '0',
      },
    );
  return newModel()..applyEvent(tree.snapshot());
}

/// Recalls [args] and checks the draft and what a resubmit records.
void _recallsAs(String args, String expected) {
  final model = _reviewed(args);
  model.handle(up);
  expect(model.draft.text, expected);
  final submit = sent(model.handle(enter), 'submit').single;
  expect(submit['text'], expected);
  // The engine's parse of the resubmitted text gives back the arguments.
  expect(commandArguments(expected, 'review'), args);
}

void main() {
  test('Pending submit too large to recall', () {
    final model = newModel()..applyEvent(emptySnapshot());
    final prompt = filler(700 * kib);
    model.draft.replace(prompt);
    final id = sent(model.handle(enter), 'submit').single['id'];
    for (var i = 0; i < 3; i++) {
      model.draft.replace(filler(mib - 2));
      model.handle(enter);
    }
    final queue = model.queue;
    expect(queue, hasLength(3));

    model.handle(up);

    expect(model.notice, 'draft full');
    expect(model.draft.isEmpty, isTrue);
    expect(model.queue, queue);
    expect(model.pending.single.id, id);
    expect(model.pending.single.text, same(prompt));
    // The recall position did not move: another Up tries the same newest
    // entry, not an older one.
    model.handle(up);
    expect(model.draft.isEmpty, isTrue);
    expect(model.notice, 'draft full');
  });

  test('Clearing twice', () {
    final model = newModel()..applyEvent(emptySnapshot());
    feed(model, [typedAtOnce(filler(3 * mib)), ctrlC]);
    expect(model.budgetUsed, 3 * mib);
    final second = filler(500 * kib, fill: 'y');
    feed(model, [typedAtOnce(second), ctrlC]);

    expect(model.clearedDraft, second);
    expect(model.budgetUsed, 500 * kib);
    model.handle(up);
    expect(model.draft.text, second);
  });

  test('Typing after clearing a full draft', () {
    final model = newModel()..applyEvent(emptySnapshot());
    feed(model, [typedAtOnce(filler(4 * mib)), ctrlC]);
    expect(model.budgetUsed, 4 * mib);

    feed(model, typed('a'));

    expect(model.clearedDraft, isNull);
    expect(model.notice, 'cleared draft discarded to make room');
    expect(model.draft.text, 'a');
    expect(model.budgetUsed, 1);
  });

  test('Recalling a literal slash prompt', () {
    final tree = TreeBuilder()..exchange('x-00000001', 'r1', prompt: '/quit');
    final model = newModel()..applyEvent(tree.snapshot());

    model.handle(up);
    expect(model.draft.text, '//quit');

    final effects = model.handle(enter);
    expect(effects.whereType<ExitClient>(), isEmpty);
    expect(sent(effects, 'submit').single['text'], '//quit');
  });

  test('Recalling a workspace command', () {
    final model = _reviewed('lib/a.dart');
    model.handle(up);
    expect(model.draft.text, '/review lib/a.dart');
  });

  test('Recalled arguments with leading indentation', () {
    _recallsAs(
      '    indented example\nnext line',
      '/review\n    indented example\nnext line',
    );
  });

  test('Recalled arguments with a blank first line', () {
    _recallsAs('\nexample', '/review\n\nexample');
  });

  test('Recalled arguments ending in a newline', () {
    _recallsAs('example\n', '/review\nexample\n');
  });

  test('Recalled arguments with trailing spaces', () {
    _recallsAs('lib/a.dart  ', '/review\nlib/a.dart  ');
  });

  test('Recall over the budget', () {
    final model = newModel()..applyEvent(emptySnapshot());
    // The running exchange's prompt is close to 1 MiB; it is in the tree.
    startTurn(model, filler(1000 * 1000));
    // 3.5 MiB pending as four steers.
    for (var i = 0; i < 4; i++) {
      model.draft.replace(filler(3584 * kib ~/ 4));
      expect(sent(model.handle(altM), 'steer'), hasLength(1));
    }
    // Three blank lines would join them in the draft.
    expect(model.budgetUsed, 3584 * kib + 6);

    model.handle(up);

    expect(model.draft.isEmpty, isTrue);
    expect(model.notice, 'draft full');
  });
}
