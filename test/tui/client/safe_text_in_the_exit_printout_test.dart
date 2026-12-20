/// terminal-client → Safe text in the exit printout.
library;

import 'package:kehai/src/tui/safe_text.dart';
import 'package:test/test.dart';

void main() {
  test('Literal escape in the printout', () {
    expect(
      safePlain(
        '\x1b'
        r'\u{1B}',
      ),
      r'\u{001B}\\u{1B}',
    );
    // An ordinary backslash, such as a Windows path separator, is doubled.
    expect(safePlain(r'C:\work'), r'C:\\work');
    // Tab and line feed stay; a lone surrogate is a marker.
    expect(safePlain('a\tb\nc'), 'a\tb\nc');
    expect(safePlain('\uD800'), r'\u{FFFD}');
    expect(safePlain('\x7f'), r'\u{007F}');
  });
}
