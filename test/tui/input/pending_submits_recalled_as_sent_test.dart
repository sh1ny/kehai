// terminal-input → Pending submits recalled as sent.
import 'package:test/test.dart';

import 'composer_support.dart';

void main() {
  test('Pending escaped slash', () {
    final model = newModel()..applyEvent(emptySnapshot());
    feed(model, typed('//quit'));
    final id = sent(model.handle(enter), 'submit').single['id']! as String;
    // The engine strips the escape: the exchange's prompt is `/quit`.
    apply(model, exchangeStarts('x-00000001', id, '/quit'));

    model.handle(up);
    expect(model.draft.text, '//quit');
    expect(sent(model.handle(enter)), isEmpty);
    expect(model.queue, ['//quit']);

    final effects = apply(model, [
      admitted(id, 'x-00000001'),
      ...exchangeEnds('x-00000001', id),
    ]);

    final submits = sent(effects, 'submit');
    expect(submits, hasLength(1));
    // `//quit` gives the model the literal prompt `/quit`.
    expect(submits.single['text'], '//quit');
    expect(model.queue, isEmpty);
  });

  test('Pending workspace command', () {
    final model = newModel()..applyEvent(emptySnapshot());
    feed(model, typed('/review lib/a.dart'));
    final id = sent(model.handle(enter), 'submit').single['id']! as String;

    model.handle(up);
    expect(model.draft.text, '/review lib/a.dart');
    expect(sent(model.handle(enter)), isEmpty);

    final effects = apply(model, [
      admitted(id, 'x-00000001'),
      ...exchangeStarts('x-00000001', id, 'expanded review'),
      ...exchangeEnds('x-00000001', id),
    ]);

    final submits = sent(effects, 'submit');
    expect(submits, hasLength(1));
    expect(submits.single['text'], '/review lib/a.dart');
  });
}
