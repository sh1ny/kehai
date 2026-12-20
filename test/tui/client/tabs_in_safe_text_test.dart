/// terminal-client → Tabs in safe text.
library;

import 'package:kehai/src/tui/input/events.dart';
import 'package:kehai/src/tui/view/dock_layout.dart';
import 'package:test/test.dart';

import 'client_support.dart';

const _ctrlO = KeyEvent(Key.char, char: 'o', ctrl: true);

void main() {
  test('Tab in an approval target', () async {
    for (final (target, shown, marker) in [
      ('lib/a\tb.dart', 'lib/a\\u{0009}b.dart', true),
      ('lib/a    b.dart', 'lib/a    b.dart', false),
    ]) {
      final model = sizedModel(60, 12);
      openPermission(model, 'write', {
        'path': target,
        'target': target,
        'outside': false,
        'content': 'x\n',
      });

      final dock = frameOf(model);
      expect(dock.texts(RowKind.target), [shown]);
      final y = dock.rows.indexWhere((r) => r.kind == RowKind.target);
      var state = await paint(dock, 60, 12);
      expect(cells(state, 5, y, 1).single.$2, marker);
      if (!marker) {
        expect(cells(state, 5, y, 4), everyElement((' ', false)));
      }

      model.handle(_ctrlO);
      final detail = frameOf(model);
      expect(detail.texts(RowKind.detail), contains(shown));
      final dy = detail.rows.indexWhere((r) => r.text == shown);
      state = await paint(detail, 60, 12);
      expect(cells(state, 5, dy, 1).single.$2, marker);
    }
  });
}
