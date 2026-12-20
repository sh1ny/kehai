/// The Windows console modes the fullscreen client needs (design D3).
///
/// Input: VT input mode, so the console sends key, paste and mouse input as
/// VT sequences, plus window input for buffer-size records; no line
/// editing, echo, Ctrl+C processing or quick-edit selection. Output: VT
/// processing. The original modes are restored on exit.
library;

import 'dart:ffi';

import 'package:ffi/ffi.dart';

const _processedInput = 0x1;
const _lineInput = 0x2;
const _echoInput = 0x4;
const _windowInput = 0x8;
const _mouseInput = 0x10;
const _quickEdit = 0x40;
const _extendedFlags = 0x80;
const _vtInput = 0x200;
const _vtProcessing = 0x4;

/// The console mode calls, or a stand-in for them.
abstract interface class ConsoleModes {
  /// The input mode, or null when standard input is not a console.
  int? get input;

  /// The output mode, or null when standard output is not a console.
  int? get output;

  /// Sets the input mode; returns whether it was set.
  bool setInput(int mode);

  /// Sets the output mode; returns whether it was set.
  bool setOutput(int mode);
}

/// The input mode the reader needs, derived from [original].
int readerConsoleInputMode(int original) =>
    (original &
        ~(_processedInput |
            _lineInput |
            _echoInput |
            _mouseInput |
            _quickEdit)) |
    _windowInput |
    _extendedFlags |
    _vtInput;

/// Sets the reader's console modes and returns the function that restores
/// the original ones. Throws when VT input mode cannot be set: the client
/// cannot read keys without it. The restore runs at most once.
void Function() enterReaderConsoleMode(ConsoleModes modes) {
  final input = modes.input;
  final output = modes.output;
  if (input == null || !modes.setInput(readerConsoleInputMode(input))) {
    throw StateError('the console does not accept VT input mode');
  }
  final setOutput =
      output != null &&
      output & _vtProcessing == 0 &&
      modes.setOutput(output | _vtProcessing);
  var restored = false;
  return () {
    if (restored) return;
    restored = true;
    modes.setInput(input);
    if (setOutput) modes.setOutput(output);
  };
}

/// [ConsoleModes] of the process's standard handles through kernel32.
final class Kernel32ConsoleModes implements ConsoleModes {
  Kernel32ConsoleModes()
    : _getStd = _lib.lookupFunction<IntPtr Function(Int32), int Function(int)>(
        'GetStdHandle',
      ),
      _get = _lib
          .lookupFunction<
            Int32 Function(IntPtr, Pointer<Uint32>),
            int Function(int, Pointer<Uint32>)
          >('GetConsoleMode'),
      _set = _lib
          .lookupFunction<
            Int32 Function(IntPtr, Uint32),
            int Function(int, int)
          >('SetConsoleMode');

  static final _lib = DynamicLibrary.open('kernel32.dll');

  final int Function(int) _getStd;
  final int Function(int, Pointer<Uint32>) _get;
  final int Function(int, int) _set;

  int? _mode(int std) {
    final out = calloc<Uint32>();
    try {
      return _get(_getStd(std), out) == 0 ? null : out.value;
    } finally {
      calloc.free(out);
    }
  }

  @override
  int? get input => _mode(-10);

  @override
  int? get output => _mode(-11);

  @override
  bool setInput(int mode) => _set(_getStd(-10), mode) != 0;

  @override
  bool setOutput(int mode) => _set(_getStd(-11), mode) != 0;
}
