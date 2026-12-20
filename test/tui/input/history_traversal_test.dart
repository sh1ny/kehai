// terminal-input → History traversal.
import 'package:test/test.dart';

import 'composer_support.dart';

void main() {
  test('Edited recall ends traversal', () {
    final model = newModel()..applyEvent(emptySnapshot());
    completeTurn(model, 'one', 'x-00000001');
    completeTurn(model, 'two', 'x-00000002');

    feed(model, [up, ...typed('!')]);
    expect(model.draft.text, 'two!');

    model.handle(up);

    expect(model.draft.text, 'two!');
    expect(model.draft.cursor, 0);
    // Further Ups keep moving the cursor, never recalling `one`.
    model.handle(up);
    expect(model.draft.text, 'two!');
  });
}
