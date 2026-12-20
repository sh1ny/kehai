/// The real terminal under the fullscreen client: the input mode, the
/// reporting modes, the reader isolate and the decoder (design D2, D3).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:nocterm/nocterm.dart' show Size;

import '../input/decoder.dart';
import '../input/events.dart';
import '../input/reader_isolate.dart';
import '../terminal/posix_terminal_mode.dart';
import '../terminal/windows_console_mode.dart';
import 'terminal_session.dart';

const _esc = '\x1b';

/// Turns on bracketed paste, the keyboard protocols, focus reports and, on
/// Windows, win32 input mode.
String _enableReporting() => [
  '$_esc[?2004h',
  '$_esc[>1u',
  '$_esc[>4;2m',
  '$_esc[?1004h',
  if (Platform.isWindows) '$_esc[?9001h',
].join();

/// Turns them off again, in the reverse order.
String _disableReporting() => [
  if (Platform.isWindows) '$_esc[?9001l',
  '$_esc[?1004l',
  '$_esc[>4;0m',
  '$_esc[<u',
  '$_esc[?2004l',
].join();

/// The process's terminal, opened for the fullscreen client.
final class TerminalIo {
  TerminalIo._(this._reader, this._restore);

  final InputReader _reader;
  final void Function() _restore;
  final _decoder = InputDecoder();
  final _events = StreamController<InputEvent>();
  StreamSubscription<List<InputToken>>? _batches;
  var _closed = false;

  /// The decoded input.
  Stream<InputEvent> get events => _events.stream;

  /// The backend the session draws through, writing to standard output.
  late final KehaiBackend backend = KehaiBackend(
    write: (text) => stdout.add(utf8.encode(text)),
    size: _size,
  );

  static Size _size() {
    try {
      return Size(
        stdout.terminalColumns.toDouble(),
        stdout.terminalLines.toDouble(),
      );
    } on StdoutException {
      return const Size(80, 24);
    }
  }

  /// Puts the terminal into the client's input mode and starts the reader.
  static Future<TerminalIo> open() async {
    final restore = Platform.isWindows
        ? enterReaderConsoleMode(Kernel32ConsoleModes())
        : enterReaderInputMode(LibcTerminalSettings());
    final InputReader reader;
    try {
      stdout.add(utf8.encode(_enableReporting()));
      reader = await InputReader.start();
    } on Object {
      stdout.add(utf8.encode(_disableReporting()));
      restore();
      rethrow;
    }
    final io = TerminalIo._(reader, restore);
    io._batches = reader.batches.listen(io._batch);
    return io;
  }

  void _batch(List<InputToken> batch) {
    for (final token in batch) {
      for (final event in _decoder.add(token)) {
        if (!_closed) _events.add(event);
      }
    }
    _reader.ack();
  }

  /// Stops the reader first, then restores the reporting and input modes.
  /// Runs once.
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    try {
      await _reader.stop().timeout(const Duration(seconds: 1));
    } on Object {
      // The modes are restored whether or not the reader stopped in time.
    } finally {
      await _batches?.cancel();
      try {
        stdout.add(utf8.encode(_disableReporting()));
      } on Object {
        // Standard output is gone; the input mode is still restored.
      }
      _restore();
      unawaited(_events.close());
    }
  }
}
