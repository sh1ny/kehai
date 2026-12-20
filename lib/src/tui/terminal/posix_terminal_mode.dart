/// The Linux terminal mode the fullscreen reader needs (design D4, C84).
///
/// The reader reads raw bytes: no echo, no line editing, and no processing
/// that would change or act on pasted control characters. `ISIG` is off so
/// byte 0x03 reaches the decoder instead of raising `SIGINT`, `IXON` is off
/// so 0x13 and 0x11 never suspend or resume output, and CR and LF are not
/// translated. Output processing is left as it was.
library;

import 'dart:ffi';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

// Linux `termios` flag bits (asm-generic/termbits.h).
const _isig = 0x1;
const _icanon = 0x2;
const _echo = 0x8;
const _echonl = 0x40;
const _iexten = 0x8000;
const _ignbrk = 0x1;
const _brkint = 0x2;
const _parmrk = 0x8;
const _istrip = 0x20;
const _inlcr = 0x40;
const _igncr = 0x80;
const _icrnl = 0x100;
const _ixon = 0x400;
const _ixoff = 0x1000;

/// The size of Linux `struct termios` (glibc, x64 and arm64).
const int termiosSize = 60;

/// A copy of one Linux `struct termios`.
final class Termios {
  Termios(this.bytes) : assert(bytes.length >= termiosSize);

  final Uint8List bytes;

  ByteData get _data => ByteData.sublistView(bytes);

  int get iflag => _data.getUint32(0, Endian.host);
  set iflag(int v) => _data.setUint32(0, v, Endian.host);
  int get oflag => _data.getUint32(4, Endian.host);
  set oflag(int v) => _data.setUint32(4, v, Endian.host);
  int get cflag => _data.getUint32(8, Endian.host);
  set cflag(int v) => _data.setUint32(8, v, Endian.host);
  int get lflag => _data.getUint32(12, Endian.host);
  set lflag(int v) => _data.setUint32(12, v, Endian.host);

  // c_cc starts at offset 17 after the one-byte c_line.
  int get minBytes => bytes[17 + 6];
  set minBytes(int v) => bytes[17 + 6] = v;
  int get waitTenths => bytes[17 + 5];
  set waitTenths(int v) => bytes[17 + 5] = v;

  Termios copy() => Termios(Uint8List.fromList(bytes));
}

/// Reads and writes the terminal settings of standard input.
abstract interface class TerminalSettings {
  Termios read();
  void write(Termios settings);
}

/// The reader's input mode derived from [original].
Termios readerInputMode(Termios original) {
  final mode = original.copy();
  mode.iflag &=
      ~(_ignbrk |
          _brkint |
          _parmrk |
          _istrip |
          _inlcr |
          _igncr |
          _icrnl |
          _ixon |
          _ixoff);
  mode.lflag &= ~(_isig | _icanon | _echo | _echonl | _iexten);
  mode.minBytes = 1;
  mode.waitTenths = 0;
  return mode;
}

/// Runs [body] with the reader's input mode and restores the original
/// settings when it completes or fails.
Future<T> withReaderInputMode<T>(
  TerminalSettings settings,
  Future<T> Function() body,
) async {
  final restore = enterReaderInputMode(settings);
  try {
    return await body();
  } finally {
    restore();
  }
}

/// Sets the reader's input mode and returns the function that restores the
/// original settings. The restore runs at most once.
void Function() enterReaderInputMode(TerminalSettings settings) {
  final original = settings.read();
  settings.write(readerInputMode(original));
  var restored = false;
  return () {
    if (restored) return;
    restored = true;
    settings.write(original);
  };
}

/// [TerminalSettings] of a file descriptor through libc `tcgetattr` and
/// `tcsetattr`.
final class LibcTerminalSettings implements TerminalSettings {
  LibcTerminalSettings({this.fd = 0})
    : _get = DynamicLibrary.process()
          .lookupFunction<
            Int32 Function(Int32, Pointer<Uint8>),
            int Function(int, Pointer<Uint8>)
          >('tcgetattr'),
      _set = DynamicLibrary.process()
          .lookupFunction<
            Int32 Function(Int32, Int32, Pointer<Uint8>),
            int Function(int, int, Pointer<Uint8>)
          >('tcsetattr');

  final int fd;
  final int Function(int, Pointer<Uint8>) _get;
  final int Function(int, int, Pointer<Uint8>) _set;

  @override
  Termios read() {
    final buffer = calloc<Uint8>(termiosSize);
    try {
      if (_get(fd, buffer) != 0) {
        throw StateError('cannot read the terminal settings');
      }
      return Termios(Uint8List.fromList(buffer.asTypedList(termiosSize)));
    } finally {
      calloc.free(buffer);
    }
  }

  @override
  void write(Termios settings) {
    final buffer = calloc<Uint8>(termiosSize);
    try {
      buffer.asTypedList(termiosSize).setAll(0, settings.bytes);
      // TCSANOW: input already typed stays readable.
      if (_set(fd, 0, buffer) != 0) {
        throw StateError('cannot set the terminal settings');
      }
    } finally {
      calloc.free(buffer);
    }
  }
}
