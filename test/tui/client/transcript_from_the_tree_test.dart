// Transcript from the tree: blocks in tree order, built only from
// snapshot, update and stream events.
import 'package:kehai/src/tui/model/transcript.dart';
import 'package:test/test.dart';

import 'tree_rig.dart';

int _count(String text, String part) => part.allMatches(text).length;

void main() {
  test('Step commits after streaming', () {
    final rig = TreeRig();
    rig.snapshot(treeOf(steps: {stepKey(2): step(state: 'running')}), turn: 2);
    rig.stream(2, 'Hel');
    rig.stream(2, 'lo');
    expect(rig.shown, contains('Hello'));
    final streaming = rig.model.transcript.blocks.singleWhere(
      (b) => b.kind == BlockKind.text,
    );
    expect(streaming.active, isTrue);

    rig.update('body/steps/${stepKey(2)}', 'merge', {
      'state': 'completed',
      'output': [textEntry('Hello')],
    }, turn: 2);

    expect(_count(rig.text, 'Hello'), 1);
    final settled = rig.model.transcript.blocks.singleWhere(
      (b) => b.kind == BlockKind.text,
    );
    expect(settled.text, 'Hello');
    expect(settled.settled, isTrue);
  });

  test('Steer block', () {
    final rig = TreeRig();
    rig.snapshot(treeOf(), turn: 13);
    rig.update(
      'body/steps/${stepKey(14)}',
      'set',
      step(
        state: 'running',
        steers: [
          {'request': 'r9', 'text': 'use the fake clock'},
        ],
      ),
      turn: 14,
    );
    rig.update('body/steps/${stepKey(14)}', 'merge', {
      'state': 'completed',
      'output': [textEntry('Switched the test to the fake clock.')],
    }, turn: 14);

    final rows = rig.shown;
    final title = rows.indexOf('you (steer, step 14)');
    expect(title, isNonNegative);
    expect(rows[title + 1], 'use the fake clock');
    expect(
      rows.indexOf('Switched the test to the fake clock.'),
      greaterThan(title + 1),
    );
  });

  test('Resync mid-stream', () {
    final rig = TreeRig();
    final running = treeOf(steps: {stepKey(2): step(state: 'running')});
    rig.snapshot(running, turn: 2);
    rig.stream(2, 'Hel');
    expect(rig.shown, contains('Hel'));

    rig.resync();
    rig.stream(2, 'lo');
    rig.snapshot(running, turn: 2);
    // The rebuilt transcript holds only what the snapshot says.
    expect(rig.text, isNot(contains('Hel')));
    rig.stream(2, 'lo');
    expect(rig.text, isNot(contains('lo')));

    rig.update('body/steps/${stepKey(2)}', 'merge', {
      'state': 'completed',
      'output': [textEntry('Hello')],
    }, turn: 2);
    expect(rig.shown, contains('Hello'));
    expect(_count(rig.text, 'Hel'), 1);
    expect(_count(rig.text, 'lo'), 1);
  });

  test('Rewind', () {
    final rig = TreeRig();
    Map<String, Object?> exchange(String prompt) => {
      'request': 'r-$prompt',
      'prompt': prompt,
      'state': 'completed',
      'first': 1,
    };
    rig.snapshot(
      treeOf(
        exchanges: {
          'x-00000001': exchange('first question'),
          'x-00000002': exchange('second question'),
          'x-00000003': exchange('third question'),
        },
        steps: {
          stepKey(2): step(
            exchange: 'x-00000002',
            output: [textEntry('second answer')],
          ),
          stepKey(3): step(
            exchange: 'x-00000003',
            output: [textEntry('third answer')],
          ),
        },
      ),
      turn: 3,
    );
    expect(rig.shown, containsAll(['second question', 'third answer']));

    rig.resync();
    rig.snapshot(
      treeOf(exchanges: {'x-00000001': exchange('first question')}),
      turn: 1,
    );

    expect(rig.shown, contains('first question'));
    for (final gone in [
      'second question',
      'second answer',
      'third question',
      'third answer',
    ]) {
      expect(rig.shown, isNot(contains(gone)));
    }
  });
}
