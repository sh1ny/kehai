// terminal-input → Composer submit and newline keys.
import 'package:kehai/src/tui/input/events.dart';
import 'package:kehai/src/tui/keys/newline_keys.dart';
import 'package:test/test.dart';

import 'composer_support.dart';

void main() {
  test('Multi-line typed draft', () {
    final model = newModel()..applyEvent(emptySnapshot());
    final effects = feed(model, [
      ...typed('fix'),
      shiftEnter,
      ...typed('the test'),
      enter,
    ]);

    final submits = sent(effects, 'submit');
    expect(submits, hasLength(1));
    expect(submits.single['text'], 'fix\nthe test');
    expect(model.draft.isEmpty, isTrue);
  });

  test('Ctrl+J where Shift+Enter is not reported', () {
    final model = newModel(qualified: {NewlineKey.ctrlJ})
      ..applyEvent(emptySnapshot());
    final effects = feed(model, [...typed('abcd'), left, left, ctrlJ]);

    expect(sent(effects), isEmpty);
    expect(model.draft.text, 'ab\ncd');
    expect(model.draft.cursor, 3);
  });

  test('Newline hint on an unidentified terminal', () {
    expect(identifyTerminal(const {}, windowsConsole: false), isNull);
    final model = newModel()..applyEvent(emptySnapshot());
    // A win32-input-mode report of a plain key carries a Shift flag that is
    // clear; it is no evidence that Shift+Enter is forwarded.
    feed(model, [
      const KeyEvent(Key.char, char: 'a'),
      const KeyEvent(Key.enter),
    ]);
    expect(model.composerHint, 'Ctrl+J newline');
    expect(model.composerHint, isNot(contains('Shift+Enter')));
    expect(model.helpLines.join('\n'), contains('Ctrl+J newline'));

    // Once a Shift+Enter has arrived as a newline, the hint names it.
    feed(model, [shiftEnter]);
    expect(model.composerHint, 'Shift+Enter or Ctrl+J newline');
  });

  test('Newline hint from the qualification table', () {
    final model = newModel(qualified: {NewlineKey.shiftEnter});
    expect(model.composerHint, 'Shift+Enter newline');
    expect(model.composerHint, isNot(contains('Ctrl+J')));
    expect(model.helpLines.join('\n'), isNot(contains('Ctrl+J')));

    // The table the client keys by the identified terminal.
    final gnome = identifyTerminal(const {
      'VTE_VERSION': '7600',
    }, windowsConsole: false);
    expect(gnome, QualifiedTerminal.gnomeTerminal);
    expect(newlineHint(qualifiedNewlineKeys[gnome]!), 'Ctrl+J newline');
    final wt = identifyTerminal(const {
      'WT_SESSION': 'a1b2',
    }, windowsConsole: true);
    expect(
      newlineHint(qualifiedNewlineKeys[wt]!),
      'Shift+Enter or Ctrl+J newline',
    );
    expect(
      identifyTerminal(const {}, windowsConsole: true),
      QualifiedTerminal.conhost,
    );
  });

  test('Paste never submits', () {
    final model = newModel()..applyEvent(emptySnapshot());
    final lines = [
      for (var i = 0; i < 200; i++) i % 7 == 3 ? '' : '\tline $i\twith\ttabs',
    ];
    final text = lines.join('\n');

    final pasted = feed(model, [paste(text)]);
    expect(sent(pasted), isEmpty);
    expect(model.draft.text, text);

    final submits = sent(model.handle(enter), 'submit');
    expect(submits, hasLength(1));
    expect(submits.single['text'], text);
  });

  test('Empty draft', () {
    final model = newModel()..applyEvent(emptySnapshot());
    feed(model, [...typed('  '), shiftEnter, ...typed(' '), shiftEnter]);
    final before = model.draft.text;
    expect(before, '  \n \n');

    final effects = model.handle(enter);

    expect(sent(effects), isEmpty);
    expect(model.draft.text, before);
    expect(model.pending, isEmpty);
  });
}
