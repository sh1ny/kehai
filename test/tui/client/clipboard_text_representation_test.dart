// The clipboard receives the selected source text exactly, or, when it
// holds a character drawn as a marker, the whole of it in the escaped form.
import 'package:kehai/src/tui/clipboard/clipboard_routes.dart';
import 'package:kehai/src/tui/clipboard/copier.dart';
import 'package:kehai/src/tui/clipboard/selection_copy.dart';
import 'package:kehai/src/tui/safe_text.dart' show SafeKind;
import 'package:test/test.dart';

import 'clipboard_rig.dart';

/// The text a copy of [argument], selected whole in a card head, hands
/// over with a [limit].
PayloadResult? argumentCopy(String argument, {int limit = 4 << 20}) {
  final source = ListSource([
    cardBlock('body/calls/c-1', tool: 'bash', argument: argument),
  ]);
  final payload = SelectionCopy(
    source,
    const SelectionPoint(0, 5, part: SelectionPart.head),
    SelectionPoint(0, 5 + argument.length, part: SelectionPart.head),
  )..begin(limit);
  PayloadResult? result;
  for (var i = 0; i < 10 && result == null; i++) {
    result = payload.step();
  }
  return result;
}

void main() {
  test('Embedded NUL on Windows', () {
    final win = FakeWin32();
    final rig = CopyRig((_) => WindowsClipboard(win));
    rig.copyResultLine('before\u0000after');
    rig.build();
    expect(win.clipboardCalls, ['open 17', 'empty', 'set', 'close']);
    expect(win.texts, [r'before\u{0000}after']);
    expect(rig.notices, ['copied 19 characters; control characters escaped']);
  });

  test('Literal marker text beside a real control character', () {
    final win = FakeWin32();
    final rig = CopyRig((_) => WindowsClipboard(win));
    rig.copyNow('\u001b and \\u{1B}');
    expect(win.texts, [r'\u{001B} and \\u{1B}']);
    expect(rig.notices.single, endsWith('control characters escaped'));
  });

  test('Tab in a tool argument', () {
    final result = argumentCopy('a\tb\\c');
    expect(result, isA<PayloadText>());
    final text = result! as PayloadText;
    expect(text.text, r'a\u{0009}b\\c');
    expect(text.escaped, isTrue);
    expect(
      CopyNotices.copied(text.characters, escaped: true),
      endsWith('control characters escaped'),
    );
    // The limit is checked on the 13 bytes handed over.
    expect(argumentCopy('a\tb\\c', limit: 13), isA<PayloadText>());
    expect(argumentCopy('a\tb\\c', limit: 12), isA<PayloadRefused>());
  });

  test('Line feed in a tool argument', () {
    final win = FakeWin32();
    final rig = CopyRig((_) => WindowsClipboard(win));
    final source = ListSource([cardBlock('body/calls/c-1', argument: 'x\ny')]);
    rig.copier.request(
      SelectionCopy(
        source,
        const SelectionPoint(0, 5, part: SelectionPart.head),
        const SelectionPoint(0, 8, part: SelectionPart.head),
      ),
    );
    rig.build();
    expect(win.texts, [r'x\u{000A}y']);
    expect(rig.notices.single, endsWith('control characters escaped'));
  });

  test('Selection ending inside an expanded tab', () {
    const text = 'abcd\tef';
    // The tab expands to the four cells from column 4; the second of them
    // is column 5.
    final tabStart = columnsOf(text, 0, 4, SafeKind.multiLine);
    expect(columnsOf(text, 0, 5, SafeKind.multiLine) - tabStart, 4);
    final end = characterAt(
      text,
      0,
      text.length,
      SafeKind.multiLine,
      tabStart + 1,
    ).end;
    expect(end, 5, reason: 'the whole tab');
    final win = FakeWin32();
    final rig = CopyRig((_) => WindowsClipboard(win));
    rig.copier.request(
      SelectionCopy(
        ListSource([textBlock('body/steps/s-1', text)]),
        const SelectionPoint(0, 0),
        SelectionPoint(0, end),
      ),
    );
    rig.build();
    expect(win.texts, ['abcd\t']);
    expect(rig.notices, ['copied 5 characters']);
  });
}
