import 'package:kehai/src/tui/terminal/windows_console_mode.dart';
import 'package:test/test.dart';

final class _FakeModes implements ConsoleModes {
  _FakeModes(this.input, this.output, {this.acceptInput = true});

  @override
  int? input;
  @override
  int? output;
  final bool acceptInput;

  @override
  bool setInput(int mode) {
    if (!acceptInput) return false;
    input = mode;
    return true;
  }

  @override
  bool setOutput(int mode) {
    output = mode;
    return true;
  }
}

void main() {
  test('reader mode: VT input, window input, no line, echo, '
      'Ctrl+C processing or quick edit; restored once', () {
    // ENABLE_PROCESSED_INPUT | LINE | ECHO | MOUSE | QUICK_EDIT | EXTENDED.
    const original = 0x1 | 0x2 | 0x4 | 0x10 | 0x40 | 0x80;
    final modes = _FakeModes(original, 0x3);
    final restore = enterReaderConsoleMode(modes);
    expect(modes.input, 0x8 | 0x80 | 0x200);
    expect(modes.output, 0x3 | 0x4);
    restore();
    expect(modes.input, original);
    expect(modes.output, 0x3);
    modes.input = 0;
    restore();
    expect(modes.input, 0, reason: 'the restore runs once');
  });

  test('a console without VT input mode is refused', () {
    final modes = _FakeModes(0x7, 0x7, acceptInput: false);
    expect(() => enterReaderConsoleMode(modes), throwsStateError);
    expect(modes.output, 0x7);
  });
}
