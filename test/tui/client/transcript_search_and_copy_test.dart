// Transcript search: Alt+/ opens the bar without touching the draft,
// Enter and Shift+Enter move between matches, Esc closes it and restores
// the scroll position.
import 'package:kehai/src/tui/input/events.dart';
import 'package:test/test.dart';

import 'tree_rig.dart';

void main() {
  test('Search', () {
    final rig = TreeRig();
    String lines(String name, int at) => [
      for (var i = 0; i < 100; i++)
        i == at ? '$name: exit 1 here' : '$name line $i',
    ].join('\n');
    rig.snapshot(
      treeOf(
        exchangeState: 'completed',
        steps: {
          stepKey(2): step(output: [textEntry(lines('first', 5))]),
          stepKey(3): step(output: [textEntry(lines('second', 50))]),
        },
      ),
      turn: 3,
    );
    rig.input(const PasteEvent('my draft'));
    final following = rig.shown;
    expect(following.first, isNot(startsWith('first')));

    rig.input(const KeyEvent(Key.char, char: '/', alt: true));
    for (final c in 'exit 1'.split('')) {
      rig.input(KeyEvent(Key.char, char: c));
    }
    var frames = 0;
    do {
      rig.shown;
      expect(frames++, lessThan(10));
    } while (rig.model.needsFrame);

    var rows = rig.shown;
    expect(rows.first, 'first: exit 1 here');
    expect(rows.last, startsWith('/ exit 1  1/2'));

    rig.input(const KeyEvent(Key.enter));
    rows = rig.shown;
    expect(rows.first, 'second: exit 1 here');
    expect(rows.last, startsWith('/ exit 1  2/2'));

    rig.input(const KeyEvent(Key.enter, shift: true));
    rows = rig.shown;
    expect(rows.first, 'first: exit 1 here');
    expect(rows.last, startsWith('/ exit 1  1/2'));

    expect(rig.model.draft.text, 'my draft');
    rig.input(const KeyEvent(Key.escape));
    expect(rig.model.searchOpen, isFalse);
    expect(rig.shown, following);
    expect(rig.model.draft.text, 'my draft');
  });
}
