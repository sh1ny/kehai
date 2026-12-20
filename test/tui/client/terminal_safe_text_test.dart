/// terminal-client → Terminal-safe text.
@Timeout(Duration(minutes: 2))
library;

import 'package:kehai/src/tui/safe_text.dart';
import 'package:kehai/src/tui/view/dock_layout.dart';
import 'package:test/test.dart';

import 'client_support.dart';

/// A frame whose transcript holds [text] as multi-line output.
ScreenFrame _frameWith(String text) => layoutScreen(
  ScreenInput(
    columns: 60,
    rows: 12,
    status: 'kehai',
    transcript: safeLines(text, SafeKind.multiLine),
  ),
);

/// The transcript row holding [text].
int _rowOf(ScreenFrame frame, String text) =>
    frame.rows.indexWhere((r) => r.text.contains(text));

void main() {
  test('Escape sequence in tool output', () async {
    final frame = _frameWith('out \x1b]52;c;SGVsbG8=\x07 end\nclear \x1b[2J!');
    final y0 = _rowOf(frame, 'out ');
    final y1 = _rowOf(frame, 'clear ');
    expect(frame.rows[y0].text, 'out ␛]52;c;SGVsbG8=\\u{0007} end');
    expect(frame.rows[y1].text, 'clear ␛[2J!');

    final state = await paint(frame, 60, 12);
    expect(cells(state, 4, y0, 2), [('␛', true), (']', false)]);
    expect(cells(state, 19, y0, 1), [('\\', true)]);
    expect(cells(state, 6, y1, 2), [('␛', true), ('[', false)]);

    final emitted = await emittedFor(frame);
    expect(emitted, isNot(contains('\x1b]')));
    expect(emitted, isNot(contains('\x1b[2J')));
    expect(emitted, isNot(contains('\x07')));
    final drawn = drawnText(emitted);
    expect(drawn, isNot(contains('\x1b')));
    // Blank cells are not rewritten, so the spaces are not in the diff.
    expect(drawn, contains('out␛]52;c;SGVsbG8=\\u{0007}end'));
    expect(drawn, contains('clear␛[2J!'));
  });

  test('Literal escape notation', () async {
    final frame = _frameWith('a\x1b\\u{1B}');
    final y = _rowOf(frame, 'a');
    final state = await paint(frame, 60, 12);
    expect(cells(state, 0, y, 8), [
      ('a', false),
      ('␛', true),
      ('\\', false),
      ('u', false),
      ('{', false),
      ('1', false),
      ('B', false),
      ('}', false),
    ]);
    final emitted = await emittedFor(frame);
    // The marker is drawn in reverse video, the literal text after a reset.
    expect(emitted, contains('\x1b[7m␛'));
    final drawn = drawnText(emitted);
    expect(drawn, isNot(contains('\x1b')));
    expect(drawn, contains('a␛\\u{1B}'));
  });

  test('Invalid surrogate', () async {
    final frame = _frameWith('x\uD800\uFFFDy');
    final y = _rowOf(frame, 'x');
    final state = await paint(frame, 60, 12);
    expect(cells(state, 0, y, 4), [
      ('x', false),
      ('\uFFFD', true),
      ('\uFFFD', false),
      ('y', false),
    ]);
    final emitted = await emittedFor(frame);
    expect(drawnText(emitted), contains('x\uFFFD\uFFFDy'));
    expect('\uFFFD'.allMatches(emitted).length, greaterThanOrEqualTo(2));
    expect(emitted.codeUnits.where((u) => u >= 0xd800 && u <= 0xdfff), isEmpty);
  });
}
