/// terminal-client → Dock growth order.
library;

import 'package:kehai/src/tui/input/events.dart';
import 'package:kehai/src/tui/view/dock_layout.dart';
import 'package:test/test.dart';

import 'client_support.dart';

const _down = KeyEvent(Key.down);

final _choices = [
  for (var i = 1; i <= 10; i++) 'choice number $i with a longer label',
];

void main() {
  test('Target gets the spare rows', () {
    final model = sizedModel(60, 12);
    openPermission(model, 'write', {
      'path': 'lib/a.dart',
      'target': 'lib/a.dart',
      'outside': false,
      'content': [for (var i = 1; i <= 20; i++) 'line $i'].join('\n'),
    });
    final frame = frameOf(model);
    expect(frame.count(RowKind.promptTitle) + frame.count(RowKind.choice), 2);
    expect(frame.count(RowKind.target) + frame.count(RowKind.preview), 6);
    expect(
      frame.texts(RowKind.preview).last,
      matches(r'^\+\d+ rows \(Ctrl\+O\)$'),
    );
    expect(frame.count(RowKind.transcript), 2);
  });

  test('Ten choices with a turn running and a queue', () {
    final model = sizedModel(60, 12);
    runTurn(model);
    queueMessages(model, 2);
    openQuestion(model, 'Which one?', _choices);
    final frame = frameOf(model);
    expect(frame.rows, hasLength(12));
    expect(frame.count(RowKind.status), 1);
    expect(frame.count(RowKind.working), 1);
    expect(frame.count(RowKind.composer), 1);
    expect(frame.count(RowKind.transcript), 2);
    expect(frame.count(RowKind.promptTitle), 1);
    expect(frame.texts(RowKind.queue), ['2 queued']);
    expect(frame.texts(RowKind.target), ['Which one?']);
    expect(frame.count(RowKind.choice), 4);

    for (var i = 0; i < 5; i++) {
      model.handle(_down);
    }
    final moved = frameOf(model);
    expect(moved.count(RowKind.choice), 4);
    expect(moved.choiceFirst, 2);
    expect(moved.texts(RowKind.choice).last, startsWith('▸ 6 '));
  });

  test('Ten choices at the minimum size', () {
    final model = sizedModel(60, 12);
    openQuestion(model, 'Which one?', _choices);
    final frame = frameOf(model);
    expect(frame.count(RowKind.promptTitle), 1);
    final visible = frame.count(RowKind.choice);
    expect(visible, inInclusiveRange(2, 9));
    expect(frame.choiceFirst, 0);
    for (var i = 0; i < visible; i++) {
      model.handle(_down);
    }
    final moved = frameOf(model);
    expect(moved.choiceFirst, 1);
    expect(moved.texts(RowKind.choice).last, startsWith('▸ ${visible + 1} '));
  });
}
