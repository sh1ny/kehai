/// Terminal input for the probe through the production reader, decoder and
/// key map, or from recorded bytes.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:kehai/src/tui/input/decoder.dart';
import 'package:kehai/src/tui/input/events.dart';
import 'package:kehai/src/tui/input/reader_isolate.dart';
import 'package:kehai/src/tui/terminal/posix_terminal_mode.dart';
import 'package:kehai/src/tui/terminal/windows_console_mode.dart';

const _esc = '\x1b';

/// The reporting modes the client turns on, in order: bracketed paste, the
/// kitty keyboard protocol's disambiguation, modifyOtherKeys, focus
/// reports, and win32-input-mode on Windows.
String enableReporting() => [
  '$_esc[?2004h',
  '$_esc[>1u',
  '$_esc[>4;2m',
  '$_esc[?1004h',
  if (Platform.isWindows) '$_esc[?9001h',
].join();

/// Turns the reporting modes off again.
String disableReporting() => [
  if (Platform.isWindows) '$_esc[?9001l',
  '$_esc[?1004l',
  '$_esc[>4;0m',
  '$_esc[<u',
  '$_esc[?2004l',
].join();

/// A decoded event with the bytes of the batch that completed it.
final class ProbeEvent {
  ProbeEvent(this.event, this.bytes);

  final InputEvent event;
  final List<int> bytes;
}

/// Output the probe writes, logged so checks can inspect it.
final class LoggedOutput {
  /// Output to [sink], or to stdout when it is null.
  LoggedOutput([this._sink]);

  final void Function(List<int>)? _sink;
  final log = BytesBuilder(copy: true);

  void write(String text) {
    final bytes = utf8.encode(text);
    log.add(bytes);
    (_sink ?? stdout.add)(bytes);
  }

  /// Whether any OSC 52 (clipboard) sequence was written.
  bool get wroteOsc52 =>
      latin1.decode(log.toBytes(), allowInvalid: true).contains('$_esc]52;');
}

/// Reads the real terminal with the production reader and decoder.
final class LiveInput {
  LiveInput._(this._stop, this._ack, this._restore, this.output);

  /// Input from [batches] instead of the terminal, for tests.
  LiveInput.fromBatches(Stream<List<InputToken>> batches, this.output)
    : _stop = (() async {}),
      _ack = (() {}),
      _restore = (() {}) {
    _sub = batches.listen(_batch);
  }

  final Future<void> Function() _stop;
  final void Function() _ack;
  final void Function() _restore;
  final LoggedOutput output;
  final _decoder = InputDecoder();
  final _events = StreamController<ProbeEvent>();
  StreamSubscription<List<InputToken>>? _sub;

  /// Every raw byte the reader acquired, in order.
  final raw = BytesBuilder(copy: true);

  /// Decoded events.
  Stream<ProbeEvent> get events => _events.stream;

  static Future<LiveInput> open(LoggedOutput output) async {
    final restore = Platform.isWindows
        ? enterReaderConsoleMode(Kernel32ConsoleModes())
        : enterReaderInputMode(LibcTerminalSettings());
    InputReader reader;
    try {
      output.write(enableReporting());
      reader = await InputReader.start();
    } on Object {
      output.write(disableReporting());
      restore();
      rethrow;
    }
    final input = LiveInput._(reader.stop, reader.ack, restore, output);
    input._sub = reader.batches.listen(input._batch);
    return input;
  }

  void _batch(List<InputToken> batch) {
    final bytes = <int>[
      for (final token in batch)
        if (token is BytesToken)
          for (final s in token.segments) ...s.bytes
        else if (token is EscTimeoutToken)
          0x1b,
    ];
    raw.add(bytes);
    for (final token in batch) {
      for (final event in _decoder.add(token)) {
        _events.add(ProbeEvent(event, bytes));
      }
    }
    _ack();
  }

  /// Stops reading and restores the terminal.
  Future<void> close() async {
    try {
      await _stop().timeout(const Duration(seconds: 1));
    } finally {
      await _sub?.cancel();
      output.write(disableReporting());
      _restore();
      // Not awaited: the future waits until a listener takes the end of
      // the stream, and a paused iterator never does, which kept the keys
      // and binding runs from writing their result.
      unawaited(_events.close());
    }
  }
}

/// Decodes recorded bytes in chunks of [chunk] bytes, as separate reads.
List<InputEvent> decodeRecorded(List<int> bytes, {int chunk = 4096}) {
  final decoder = InputDecoder();
  final out = <InputEvent>[];
  for (var i = 0; i < bytes.length; i += chunk) {
    final end = i + chunk < bytes.length ? i + chunk : bytes.length;
    out.addAll(decoder.add(BytesToken.of(bytes.sublist(i, end))));
  }
  // A trailing ESC is held by the reader and resolved by its timeout.
  if (bytes.isNotEmpty && bytes.last == 0x1b) {
    out.addAll(decoder.add(const EscTimeoutToken()));
  }
  return out;
}
