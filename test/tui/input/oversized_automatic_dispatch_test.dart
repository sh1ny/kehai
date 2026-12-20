// terminal-input → Oversized automatic dispatch.
import 'package:test/test.dart';

import 'composer_support.dart';

void main() {
  test('Deferred queue too large', () {
    final model = newModel()..applyEvent(emptySnapshot());
    final id = startTurn(model, 'go');
    final first = filler(700 * kib, fill: 'a');
    final second = filler(400 * kib, fill: 'b');
    expect(sent(model.select(effort: 'high'), 'select'), hasLength(1));
    model.draft.replace(first);
    model.handle(enter);

    // The turn ends `done` while the selection's reply is not drawn yet.
    expect(sent(apply(model, exchangeEnds('x-00000001', id))), isEmpty);
    expect(model.dispatchPending, isTrue);
    model.draft.replace(second);
    expect(sent(model.handle(enter)), isEmpty);
    expect(model.queue, [first, second]);

    final effects = [
      ...model.applyEvent({
        'type': 'reply',
        'to': 'select',
        'ok': true,
        'effort': 'high',
      }),
      ...model.frameWritten(),
    ];

    expect(sent(effects, 'submit'), isEmpty);
    expect(model.queue, isEmpty);
    expect(model.dispatchPending, isFalse);
    expect(model.draft.text, '$first\n\n$second');
    expect(model.notice, 'too large to send in one message (limit 1 MiB)');
  });
}
