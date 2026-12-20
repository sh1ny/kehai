// terminal-input → Draft editing and history.
import 'dart:io';

import 'package:kehai/src/tui/input/events.dart';
import 'package:test/test.dart';

import 'composer_support.dart';

void main() {
  test('Recall history', () {
    final model = newModel()..applyEvent(emptySnapshot());
    completeTurn(model, 'one', 'x-00000001');
    completeTurn(model, 'two', 'x-00000002');

    model.handle(up);
    expect(model.draft.text, 'two');
    model.handle(up);
    expect(model.draft.text, 'one');
  });

  test('Same text submitted twice', () {
    final model = newModel()..applyEvent(emptySnapshot());
    completeTurn(model, 'first', 'x-00000001');
    completeTurn(model, 'again', 'x-00000002');
    completeTurn(model, 'again', 'x-00000003');

    model.handle(up);
    expect(model.draft.text, 'again');
    model.handle(up);
    expect(model.draft.text, 'again');
    // Two entries, not one: the next Up reaches the older prompt.
    model.handle(up);
    expect(model.draft.text, 'first');
  });

  test('Prompt removed by a rewind', () {
    final model = newModel()..applyEvent(emptySnapshot());
    completeTurn(model, 'older', 'x-00000001');
    final id = completeTurn(model, 'fix the parser', 'x-00000002');
    expect(id, isNotEmpty);

    final replacement = TreeBuilder()
      ..exchange('x-00000001', 'r_old', prompt: 'older');
    apply(model, [
      {'type': 'resync'},
      replacement.snapshot(),
    ]);
    model.handle(up);
    expect(model.draft.text, 'older');
    model.handle(up);
    expect(model.draft.text, 'older');

    // A replacement snapshot with no exchange leaves nothing to recall.
    final empty = newModel()..applyEvent(emptySnapshot());
    completeTurn(empty, 'fix the parser', 'x-00000001');
    apply(empty, [
      {'type': 'resync'},
      emptySnapshot(),
    ]);
    empty.handle(up);
    expect(empty.draft.isEmpty, isTrue);
  });

  test('Text returned between clear and restore', () {
    final model = newModel()..applyEvent(emptySnapshot());
    startTurn(model, 'go');
    feed(model, typed('use the fake clock'));
    final steer = sent(model.handle(altM), 'steer').single;
    feed(model, [...typed('half written'), ctrlC]);
    expect(model.clearedDraft, 'half written');

    model.applyEvent({
      'type': 'error',
      'to': steer['id'],
      'message': 'exchange closed',
    });
    expect(model.draft.text, 'use the fake clock');
    expect(model.draft.cursor, 'use the fake clock'.length);

    model.handle(up);

    expect(model.draft.text, 'use the fake clock');
    expect(model.draft.cursor, 0);
    expect(model.clearedDraft, 'half written');
  });

  test('Restore a cleared draft', () {
    final model = newModel()..applyEvent(emptySnapshot());
    feed(model, [...typed('half written'), ctrlC]);
    expect(model.draft.isEmpty, isTrue);

    model.handle(up);

    expect(model.draft.text, 'half written');
    expect(model.clearedDraft, isNull);
  });

  test('History from a resumed session', () {
    final tree = TreeBuilder()
      ..exchange('x-00000001', 'r1', prompt: 'alpha')
      ..exchange('x-00000002', 'r2', prompt: 'beta');
    final model = newModel()..applyEvent(tree.snapshot());

    model.handle(up);

    expect(model.draft.text, 'beta');
    // Recall reads the mirror: the model's code has no file access at all.
    for (final file in Directory('lib/src/tui/model').listSync()) {
      if (file is File && file.path.endsWith('.dart')) {
        expect(
          file.readAsStringSync(),
          isNot(contains("import 'dart:io'")),
          reason: file.path,
        );
      }
    }
  });

  test('editing moves and deletes by grapheme, word and row', () {
    final model = newModel()..applyEvent(emptySnapshot());
    // A family emoji is one grapheme of several code points.
    feed(model, [...typed('ab '), typedAtOnce('👨‍👩‍👧'), ...typed(' cd')]);
    feed(model, [left, left, left, left]);
    expect(model.draft.cursor, 'ab '.length);
    feed(model, [const KeyEvent(Key.right)]);
    expect(model.draft.cursor, 'ab 👨‍👩‍👧'.length);
    feed(model, [backspace]);
    expect(model.draft.text, 'ab  cd');

    feed(model, [
      const KeyEvent(Key.end),
      const KeyEvent(Key.left, ctrl: true),
    ]);
    expect(model.draft.cursor, 'ab  '.length);
    feed(model, [const KeyEvent(Key.left, alt: true)]);
    expect(model.draft.cursor, 0);
    feed(model, [const KeyEvent(Key.right, ctrl: true)]);
    expect(model.draft.cursor, 2);
    feed(model, [const KeyEvent(Key.char, char: 'w', ctrl: true)]);
    expect(model.draft.text, '  cd');

    model.draft.replace('first row\nsecond');
    feed(model, [up]);
    expect(model.draft.cursor, 'second'.length);
    feed(model, [down]);
    expect(model.draft.cursor, 'first row\nsecond'.length);
  });
}
