// What search covers: the text the mirror holds, never card output.
import 'package:kehai/src/tui/input/events.dart';
import 'package:kehai/src/tui/model/search.dart';
import 'package:test/test.dart';

import 'tree_rig.dart';

const _ctrlO = KeyEvent(Key.char, char: 'o', ctrl: true);

/// A finished exchange whose one card's output holds `segfault`.
Map<String, Object?> _tree() => treeOf(
  exchangeState: 'completed',
  steps: {
    stepKey(2): step(output: [callEntry('c-run'), textEntry('It crashed.')]),
  },
  calls: {
    'c-run': call(
      input: {'command': './run'},
      envelope: 'error',
      summary: 'exit 139',
      handle: 'run',
    ),
  },
);

/// The bar after searching for `segfault` until the scan is done.
String _search(TreeRig rig) {
  rig.input(const KeyEvent(Key.char, char: '/', alt: true));
  rig.input(const PasteEvent('segfault'));
  var frames = 0;
  do {
    rig.shown;
    expect(frames++, lessThan(10));
  } while (rig.model.needsFrame);
  return rig.shown.last;
}

void main() {
  test('Match only in card output', () {
    final output = [
      for (var i = 1; i <= 30; i++) i == 12 ? 'segfault at 0x0' : 'line $i',
    ];

    final cached = TreeRig();
    cached.input(_ctrlO);
    cached.snapshot(_tree(), turn: 3);
    cached.serve({'run': output});
    expect(cached.shown, contains('segfault at 0x0'));
    final withPages = _search(cached);

    final uncached = TreeRig();
    uncached.snapshot(_tree(), turn: 3);
    expect(uncached.text, isNot(contains('segfault')));
    final withoutPages = _search(uncached);

    expect(withPages, contains(noMatchesText));
    expect(withPages, contains(cardOutputNotSearchedText));
    expect(withoutPages, withPages);
    expect(cached.model.search.count, 0);
  });
}
