/// The executable's finalization: run the command line, flush only the
/// standard streams that did not fail, then exit (design D19, C133; spec
/// *Engine exit skips its failed output*).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// A standard output stream of the process.
enum StdDestination {
  /// Standard output.
  stdout,

  /// Standard error.
  stderr,
}

/// What the command line returned: its exit code and the destinations whose
/// writes failed or never completed, which must not be awaited again.
typedef CliExit = ({int code, Set<StdDestination> abandoned});

/// Flushes each of [out] and [err] that [result] did not abandon, then calls
/// [exit] with the code.
///
/// A flush that fails is ignored: the process exits anyway.
Future<void> finishProcess(
  CliExit result, {
  required IOSink out,
  required IOSink err,
  required void Function(int code) exit,
}) async {
  for (final (destination, sink) in [
    (StdDestination.stdout, out),
    (StdDestination.stderr, err),
  ]) {
    if (result.abandoned.contains(destination)) continue;
    try {
      await sink.flush();
    } on Object {
      // A closed output pipe cannot be flushed; exit anyway.
    }
  }
  exit(result.code);
}

/// An [IOSink] that records a failed write or flush of the sink it wraps.
///
/// `kehai rpc` writes through it, so a failed RPC output is reported as an
/// abandoned destination and the entry point never awaits it again.
final class WatchedSink implements IOSink {
  /// Wraps [_inner]; [onFailure] runs once at the first failure.
  WatchedSink(this._inner, this.onFailure);

  final IOSink _inner;

  /// Runs once when a write or flush fails.
  final void Function() onFailure;
  bool _failed = false;

  /// Whether a write or flush failed.
  bool get failed => _failed;

  T _watch<T>(T Function() action) {
    try {
      return action();
    } on Object {
      _fail();
      rethrow;
    }
  }

  void _fail() {
    if (_failed) return;
    _failed = true;
    onFailure();
  }

  @override
  Encoding get encoding => _inner.encoding;

  @override
  set encoding(Encoding value) => _inner.encoding = value;

  @override
  void add(List<int> data) => _watch(() => _inner.add(data));

  @override
  Future<void> flush() async {
    try {
      await _watch(_inner.flush);
    } on Object {
      _fail();
      rethrow;
    }
  }

  @override
  Future<void> close() async {
    try {
      await _watch(_inner.close);
    } on Object {
      _fail();
      rethrow;
    }
  }

  @override
  Future<void> get done => _inner.done;

  @override
  void addError(Object error, [StackTrace? stackTrace]) =>
      _inner.addError(error, stackTrace);

  @override
  Future<void> addStream(Stream<List<int>> stream) async {
    await for (final chunk in stream) {
      add(chunk);
    }
  }

  @override
  void write(Object? object) => _watch(() => _inner.write(object));

  @override
  void writeAll(Iterable<Object?> objects, [String separator = '']) =>
      _watch(() => _inner.writeAll(objects, separator));

  @override
  void writeCharCode(int charCode) =>
      _watch(() => _inner.writeCharCode(charCode));

  @override
  void writeln([Object? object = '']) => _watch(() => _inner.writeln(object));
}
