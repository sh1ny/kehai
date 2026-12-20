import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// A flush held by a [GatedSink] until [release].
final class HeldFlush {
  HeldFlush._(this._when);

  final bool Function(String text) _when;
  final Completer<void> _reached = Completer<void>();
  final Completer<void> _release = Completer<void>();

  /// Completes when the held flush starts waiting.
  Future<void> get reached => _reached.future;

  /// Lets the held flush and everything after it through.
  void release() {
    if (!_release.isCompleted) _release.complete();
  }
}

/// An output sink that passes bytes on only at a flush, and can hold the
/// flush of a chosen batch: nothing reaches the reader until it is released.
final class GatedSink implements IOSink {
  GatedSink(this._inner);

  final IOSink _inner;
  final BytesBuilder _pending = BytesBuilder(copy: false);
  HeldFlush? _hold;

  /// Holds the next flush whose batch text satisfies [when].
  HeldFlush holdWhen(bool Function(String text) when) =>
      _hold = HeldFlush._(when);

  /// Holds the next flush, whatever it carries.
  HeldFlush holdNext() => holdWhen((_) => true);

  @override
  Encoding get encoding => _inner.encoding;

  @override
  set encoding(Encoding value) => _inner.encoding = value;

  @override
  void add(List<int> data) => _pending.add(data);

  @override
  Future<void> flush() async {
    final bytes = _pending.takeBytes();
    final hold = _hold;
    if (hold != null && hold._when(utf8.decode(bytes, allowMalformed: true))) {
      _hold = null;
      hold._reached.complete();
      await hold._release.future;
    }
    _inner.add(bytes);
    await _inner.flush();
  }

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
  Future<void> close() async {
    await flush();
    await _inner.close();
  }

  @override
  Future<void> get done => _inner.done;

  @override
  void write(Object? object) => add(encoding.encode('$object'));

  @override
  void writeAll(Iterable<Object?> objects, [String separator = '']) =>
      write(objects.join(separator));

  @override
  void writeCharCode(int charCode) => write(String.fromCharCode(charCode));

  @override
  void writeln([Object? object = '']) => write('$object\n');
}

/// Turns the event loop until [condition] holds; a hang guard, not a wait
/// on time.
Future<void> until(bool Function() condition) async {
  for (var i = 0; !condition(); i++) {
    if (i > 200000) throw StateError('condition never held');
    await Future<void>.delayed(Duration.zero);
  }
}
