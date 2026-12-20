// terminal-input → Large paste chip.
import 'package:characters/characters.dart';
import 'package:test/test.dart';

import 'composer_support.dart';

void main() {
  test('Chip expands at submit', () {
    final model = newModel()..applyEvent(emptySnapshot());
    final log = [
      for (var i = 0; i < 300; i++) '2026-12-20 12:00:${i % 60} INFO step $i ✓',
    ].join('\n');
    feed(model, [...typed('review this:'), paste(log)]);

    final chars = log.characters.length;
    expect(model.draft.drawn, 'review this:[paste: 300 lines, $chars chars]');
    expect(model.draft.chips, hasLength(1));

    final submits = sent(model.handle(enter), 'submit');
    expect(submits.single['text'], 'review this:$log');
  });

  test('Submit over the line limit', () {
    final model = newModel()..applyEvent(emptySnapshot());
    feed(model, [...typed('see:'), paste(filler(mib))]);
    final text = model.draft.text;

    final effects = model.handle(enter);

    expect(sent(effects), isEmpty);
    expect(model.pending, isEmpty);
    expect(model.draft.text, text);
    expect(model.draft.chips, hasLength(1));
    expect(model.notice, startsWith('prompt too large to send (limit 1 MiB)'));
  });

  test('Oversized chip expanded and cut', () {
    final model = newModel()..applyEvent(emptySnapshot());
    final big = filler(mib + mib ~/ 2);
    feed(model, [paste(big)]);
    expect(sent(model.handle(enter)), isEmpty);
    expect(
      model.notice,
      'prompt too large to send (limit 1 MiB); Alt+E expands a paste',
    );
    final used = model.budgetUsed;

    feed(model, [altE]);

    expect(model.draft.chips, isEmpty);
    expect(model.draft.text, big);
    expect(model.draft.drawn, big);
    expect(model.budgetUsed, used);

    // Backspace now deletes characters, not the whole paste.
    for (var i = 0; i < 1000; i++) {
      model.handle(backspace);
    }
    expect(model.draft.text, big.substring(0, big.length - 1000));

    // The rest of the cut, then the remainder goes out.
    model.draft.replace(big.substring(0, 900 * 1024));
    final submits = sent(model.handle(enter), 'submit');
    expect(submits.single['text'], big.substring(0, 900 * 1024));
  });

  test('Deleting a chip', () {
    final model = newModel()..applyEvent(emptySnapshot());
    final block = List.generate(20, (i) => 'row $i').join('\n');
    feed(model, [...typed('a '), paste(block)]);
    expect(model.draft.chips, hasLength(1));
    final used = model.budgetUsed;

    feed(model, [backspace]);

    expect(model.draft.text, 'a ');
    expect(model.draft.chips, isEmpty);
    expect(model.budgetUsed, used - block.length);
  });
}
