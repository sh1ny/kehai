// terminal-input → Draft size bound.
import 'package:test/test.dart';

import 'composer_support.dart';

void main() {
  test('Paste past the draft bound', () {
    final model = newModel()..applyEvent(emptySnapshot());
    startTurn(model, 'go');
    // 900 KiB pending as a steer, 1 MiB queued, the rest of 3 MiB in the
    // draft, with the blank lines between the three.
    model.draft.replace(filler(900 * kib));
    expect(sent(model.handle(altM), 'steer'), hasLength(1));
    model.draft.replace(filler(mib));
    model.handle(enter);
    expect(model.queue, hasLength(1));
    model.draft.replace(filler(3 * mib - 900 * kib - mib - 4));
    expect(model.budgetUsed, 3 * mib);
    final before = model.draft.text;
    final revision = model.draft.revision;

    model.handle(paste(filler(2 * mib)));

    expect(model.draft.text, same(before));
    expect(model.draft.revision, revision);
    expect(model.notice, 'paste refused: draft limit is 4 MiB');
  });

  test('Steer over the line limit', () {
    final model = newModel()..applyEvent(emptySnapshot());
    startTurn(model, 'go');
    model.draft.replace(filler(600 * kib));
    model.handle(enter);
    model.draft.replace(filler(600 * kib));
    model.handle(enter);
    final queued = model.queue;

    final effects = model.handle(altM);

    expect(sent(effects), isEmpty);
    expect(model.queue, queued);
    expect(model.pending.where((p) => p.steer), isEmpty);
    expect(model.notice, 'too large to send in one message (limit 1 MiB)');
  });
}
