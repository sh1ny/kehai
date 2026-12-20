/// terminal-client → Minimum window.
library;

import 'package:kehai/src/tui/input/events.dart';
import 'package:kehai/src/tui/view/dock_layout.dart';
import 'package:test/test.dart';

import 'client_support.dart';

void main() {
  test('Window too small', () {
    final model = sizedModel(80, 24);
    model.draft.replace('keep');
    model.handle(const ResizeEvent(50, 10));
    final frame = frameOf(model);
    expect(frame.tooSmall, isTrue);
    expect(frame.rows, hasLength(10));
    expect(frame.rows.first.text, windowTooSmallText);
    expect(frame.rows.last.kind, RowKind.status);
    expect(
      frame.rows.where(
        (r) => r.kind != RowKind.status && r.text != windowTooSmallText,
      ),
      everyElement(predicate<ScreenRow>((r) => r.text.isEmpty)),
    );

    // Keys other than Ctrl+C do nothing.
    for (final key in const [
      KeyEvent(Key.char, char: 'x'),
      KeyEvent(Key.enter),
      KeyEvent(Key.backspace),
      KeyEvent(Key.char, char: 'm', alt: true),
    ]) {
      expect(model.handle(key), isEmpty);
    }
    expect(model.draft.text, 'keep');
    model.handle(const KeyEvent(Key.char, char: 'c', ctrl: true));
    expect(model.draft.text, isEmpty);

    model.handle(const ResizeEvent(60, 12));
    expect(frameOf(model).tooSmall, isFalse);
  });
}
