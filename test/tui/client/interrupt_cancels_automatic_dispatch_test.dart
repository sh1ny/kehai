/// terminal-client → Interrupt cancels automatic dispatch.
library;

import 'package:kehai/src/tui/input/events.dart';
import 'package:kehai/src/tui/model/client_model.dart';
import 'package:test/test.dart';

import '../input/composer_support.dart'
    show TreeBuilder, emptySnapshot, exchangeEnds, startTurn;
import 'prompt_rig.dart';

const _ctrlD = KeyEvent(Key.char, char: 'd', ctrl: true);

/// A running turn from submit `id` with [queued] waiting behind it.
(PromptRig, String) _running(List<String> queued) {
  final rig = PromptRig();
  rig.event(emptySnapshot());
  final id = startTurn(rig.model, 'go');
  for (final text in queued) {
    rig.model.draft.replace(text);
    rig.enter();
  }
  expect(rig.model.queue, queued);
  return (rig, id);
}

void main() {
  test('Interrupt while the end record flushes', () {
    final (rig, id) = _running(['one', 'two']);
    rig.esc();
    expect(rig.interrupts, 1);
    rig.interruptReplied(running: true);
    expect(rig.sent('submit'), isEmpty);
    expect(rig.model.queue, ['one', 'two']);

    for (final event in exchangeEnds('x-00000001', id)) {
      rig.event(event);
    }
    expect(rig.sent('submit'), isEmpty);
    expect(rig.model.queue, isEmpty);
    expect(rig.model.draft.text, 'one\n\ntwo');
  });

  test('Interrupt while the request completion flushes', () {
    final (rig, id) = _running(['one', 'two']);
    final [end, completion] = exchangeEnds('x-00000001', id);
    rig.event(end);
    rig.esc();
    expect(rig.interrupts, 1);
    rig.interruptReplied(running: true);
    expect(rig.sent('submit'), isEmpty);
    expect(rig.model.queue, ['one', 'two']);

    rig.event(completion);
    expect(rig.sent('submit'), isEmpty);
    expect(rig.model.draft.text, 'one\n\ntwo');
  });

  test('Done learned from a snapshot after an interrupt', () {
    final (rig, id) = _running(['one', 'two']);
    rig.esc();
    rig.tree.resync();
    final tree = TreeBuilder()..exchange('x-00000001', id, prompt: 'go');
    rig.event(tree.snapshot());
    expect(rig.sent('submit'), isEmpty);
    expect(rig.model.queue, isEmpty);
    expect(rig.model.draft.text, 'one\n\ntwo');
  });

  test('Interrupted completion during shutdown', () {
    final (rig, id) = _running(['B']);
    expect(rig.model.draft.isEmpty, isTrue);
    final [end, completion] = exchangeEnds('x-00000001', id);
    rig.esc();
    rig.event(end);
    final effects = rig.model.handle(_ctrlD);
    expect(effects, contains(isA<ExitClient>()));
    rig.event(completion);
    expect(rig.sent('submit'), isEmpty);
    expect(rig.model.unsent, [('queued, not sent', 'B')]);
  });
}
