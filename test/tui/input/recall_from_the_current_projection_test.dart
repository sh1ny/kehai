// terminal-input → Recall from the current projection.
import 'package:test/test.dart';

import 'composer_support.dart';

void main() {
  test('Exchange before its admission reply', () {
    final model = newModel()..applyEvent(emptySnapshot());
    completeTurn(model, 'one', 'x-00000001');

    feed(model, typed('two'));
    final id = sent(model.handle(enter), 'submit').single['id']! as String;
    // The exchange reaches the mirror before the admission reply.
    apply(model, exchangeStarts('x-00000002', id, 'two'));

    model.handle(up);
    expect(model.draft.text, 'two');
    model.handle(up);
    expect(model.draft.text, 'one');
    // `two` was offered once: nothing older remains.
    model.handle(up);
    expect(model.draft.text, 'one');
  });
}
