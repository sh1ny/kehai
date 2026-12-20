/// Runs the input reader in its own isolate (design D3, D4) and hands its
/// token batches to the main isolate.
library;

import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'events.dart';
import 'posix_reader_port.dart';
import 'reader.dart';
import 'windows_reader_port.dart';

/// A running input reader.
///
/// Batches arrive on [batches]; call [ack] once for each batch consumed, so
/// the reader may send more (at most four are outstanding). [stop] ends the
/// reader and completes when its isolate has exited and released the
/// terminal.
final class InputReader {
  InputReader._(this.batches, this._ack, this._stop, this._done);

  /// Token batches in the order the reader sent them.
  final Stream<List<InputToken>> batches;
  final void Function() _ack;
  final void Function() _stop;
  final Future<void> _done;
  var _stopping = false;

  /// Starts the reader for this platform's terminal.
  static Future<InputReader> start({
    Duration escWait = const Duration(milliseconds: 50),
  }) async {
    final controller = StreamController<List<InputToken>>();
    final port = ReceivePort();
    final done = Completer<void>();
    port.listen((message) {
      switch (message) {
        case final List<InputToken> batch:
          controller.add(batch);
        case _ReaderDone(:final error):
          port.close();
          unawaited(controller.close());
          if (error != null) {
            done.completeError(StateError(error));
          } else {
            done.complete();
          }
      }
    });

    if (Platform.isWindows) {
      final signals = WindowsReaderSignals.create();
      await Isolate.spawn(
        _windowsMain,
        _WindowsStart(port.sendPort, signals, escWait),
        debugName: 'kehai-input-reader',
      );
      return InputReader._(
        controller.stream,
        signals.ack,
        signals.stop,
        done.future.whenComplete(signals.close),
      );
    }
    final pipes = PosixReaderPipes.create();
    final resizes = ProcessSignal.sigwinch.watch().listen((_) => pipes.wake());
    await Isolate.spawn(
      _posixMain,
      _PosixStart(port.sendPort, pipes, escWait),
      debugName: 'kehai-input-reader',
    );
    return InputReader._(
      controller.stream,
      pipes.ack,
      pipes.stop,
      done.future.whenComplete(() async {
        await resizes.cancel();
        pipes.close();
      }),
    );
  }

  /// Acknowledges one consumed batch.
  void ack() {
    if (!_stopping) _ack();
  }

  /// Stops the reader; completes once its isolate has exited.
  Future<void> stop() {
    if (!_stopping) {
      _stopping = true;
      _stop();
    }
    return _done;
  }
}

final class _ReaderDone {
  const _ReaderDone(this.error);
  final String? error;
}

final class _WindowsStart {
  const _WindowsStart(this.out, this.signals, this.escWait);
  final SendPort out;
  final WindowsReaderSignals signals;
  final Duration escWait;
}

final class _PosixStart {
  const _PosixStart(this.out, this.pipes, this.escWait);
  final SendPort out;
  final PosixReaderPipes pipes;
  final Duration escWait;
}

void _windowsMain(_WindowsStart start) {
  final port = WindowsReaderPort(start.signals, start.out.send);
  _runCore(port, start.out, start.escWait, port.dispose);
}

void _posixMain(_PosixStart start) {
  final port = PosixReaderPort(start.pipes, start.out.send);
  _runCore(port, start.out, start.escWait, port.dispose);
}

void _runCore(
  ReaderPort port,
  SendPort out,
  Duration escWait,
  void Function() dispose,
) {
  String? error;
  try {
    ReaderCore(port, escWait: escWait).run();
  } on Object catch (e) {
    error = '$e';
  } finally {
    dispose();
  }
  out.send(_ReaderDone(error));
}
