/// The Windows side of the input reader (design D3): batched
/// `ReadConsoleInputW` reads of the console input buffer in VT input mode,
/// with buffer-size records kept in order among the key records.
library;

import 'dart:convert';
import 'dart:developer';
import 'dart:ffi';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import 'events.dart';
import 'reader.dart';

const _stdInputHandle = -10;
const _stdOutputHandle = -11;
const _infinite = 0xffffffff;
const _waitObject0 = 0;
const _waitTimeout = 0x102;
const _keyEvent = 1;
const _bufferSizeEvent = 4;
const _recordSize = 20;
const _recordsPerRead = 512;

/// kernel32 calls the Windows reader uses.
final class _Kernel32 {
  _Kernel32()
    : getStdHandle = _lib
          .lookupFunction<IntPtr Function(Int32), int Function(int)>(
            'GetStdHandle',
          ),
      readConsoleInput = _lib
          .lookupFunction<
            Int32 Function(IntPtr, Pointer<Uint8>, Uint32, Pointer<Uint32>),
            int Function(int, Pointer<Uint8>, int, Pointer<Uint32>)
          >('ReadConsoleInputW'),
      numberOfEvents = _lib
          .lookupFunction<
            Int32 Function(IntPtr, Pointer<Uint32>),
            int Function(int, Pointer<Uint32>)
          >('GetNumberOfConsoleInputEvents'),
      waitForMultiple = _lib
          .lookupFunction<
            Uint32 Function(Uint32, Pointer<IntPtr>, Int32, Uint32),
            int Function(int, Pointer<IntPtr>, int, int)
          >('WaitForMultipleObjects'),
      waitForSingle = _lib
          .lookupFunction<
            Uint32 Function(IntPtr, Uint32),
            int Function(int, int)
          >('WaitForSingleObject'),
      createEvent = _lib
          .lookupFunction<
            IntPtr Function(Pointer<Void>, Int32, Int32, Pointer<Utf16>),
            int Function(Pointer<Void>, int, int, Pointer<Utf16>)
          >('CreateEventW'),
      setEvent = _lib.lookupFunction<Int32 Function(IntPtr), int Function(int)>(
        'SetEvent',
      ),
      createSemaphore = _lib
          .lookupFunction<
            IntPtr Function(Pointer<Void>, Int32, Int32, Pointer<Utf16>),
            int Function(Pointer<Void>, int, int, Pointer<Utf16>)
          >('CreateSemaphoreW'),
      releaseSemaphore = _lib
          .lookupFunction<
            Int32 Function(IntPtr, Int32, Pointer<Int32>),
            int Function(int, int, Pointer<Int32>)
          >('ReleaseSemaphore'),
      closeHandle = _lib
          .lookupFunction<Int32 Function(IntPtr), int Function(int)>(
            'CloseHandle',
          ),
      screenBufferInfo = _lib
          .lookupFunction<
            Int32 Function(IntPtr, Pointer<Uint8>),
            int Function(int, Pointer<Uint8>)
          >('GetConsoleScreenBufferInfo');

  static final _lib = DynamicLibrary.open('kernel32.dll');

  final int Function(int) getStdHandle;
  final int Function(int, Pointer<Uint8>, int, Pointer<Uint32>)
  readConsoleInput;
  final int Function(int, Pointer<Uint32>) numberOfEvents;
  final int Function(int, Pointer<IntPtr>, int, int) waitForMultiple;
  final int Function(int, int) waitForSingle;
  final int Function(Pointer<Void>, int, int, Pointer<Utf16>) createEvent;
  final int Function(int) setEvent;
  final int Function(Pointer<Void>, int, int, Pointer<Utf16>) createSemaphore;
  final int Function(int, int, Pointer<Int32>) releaseSemaphore;
  final int Function(int) closeHandle;
  final int Function(int, Pointer<Uint8>) screenBufferInfo;
}

/// The stop event and credit semaphore shared by the main isolate and the
/// reader isolate. Plain handle values, so the record can be sent.
final class WindowsReaderSignals {
  const WindowsReaderSignals({required this.stopEvent, required this.credit});

  /// Creates a manual-reset stop event and a credit semaphore.
  factory WindowsReaderSignals.create() {
    final k = _Kernel32();
    final stop = k.createEvent(nullptr, 1, 0, nullptr);
    final credit = k.createSemaphore(nullptr, 0, 0x7fffffff, nullptr);
    if (stop == 0 || credit == 0) {
      throw StateError('cannot create the input reader signals');
    }
    return WindowsReaderSignals(stopEvent: stop, credit: credit);
  }

  final int stopEvent;
  final int credit;

  /// Tells the reader to stop.
  void stop() => _Kernel32().setEvent(stopEvent);

  /// Gives the reader credit for one more batch.
  void ack() => _Kernel32().releaseSemaphore(credit, 1, nullptr);

  /// Closes both handles.
  void close() {
    final k = _Kernel32();
    k.closeHandle(stopEvent);
    k.closeHandle(credit);
  }
}

/// [ReaderPort] over the console input buffer.
final class WindowsReaderPort implements ReaderPort {
  WindowsReaderPort(this.signals, this._send)
    : _input = _Kernel32().getStdHandle(_stdInputHandle),
      _output = _Kernel32().getStdHandle(_stdOutputHandle);

  final WindowsReaderSignals signals;
  final void Function(List<InputToken>) _send;
  final _k = _Kernel32();
  final int _input;
  final int _output;
  final _records = calloc<Uint8>(_recordSize * _recordsPerRead);
  final _count = calloc<Uint32>();
  final _handles = calloc<IntPtr>(2);
  final _info = calloc<Uint8>(22);
  int? _highSurrogate;

  /// Frees native memory. The signals belong to the main isolate.
  void dispose() {
    calloc
      ..free(_records)
      ..free(_count)
      ..free(_handles)
      ..free(_info);
  }

  @override
  Duration now() => Duration(microseconds: Timeline.now);

  @override
  bool get resizeInRecords => true;

  @override
  bool inputEmpty() {
    // A stop request ends reading even under continuous input.
    if (_k.waitForSingle(signals.stopEvent, 0) == _waitObject0) return true;
    if (_k.numberOfEvents(_input, _count) == 0) return true;
    return _count.value == 0;
  }

  @override
  List<ReadUnit> read() {
    if (_k.readConsoleInput(_input, _records, _recordsPerRead, _count) == 0) {
      return const [];
    }
    final n = _count.value;
    final view = ByteData.sublistView(
      _records.asTypedList(_recordSize * _recordsPerRead),
    );
    final units = <ReadUnit>[];
    var text = <int>[];
    for (var i = 0; i < n; i++) {
      final at = i * _recordSize;
      final type = view.getUint16(at, Endian.little);
      if (type == _keyEvent) {
        final down = view.getInt32(at + 4, Endian.little) != 0;
        final repeat = view.getUint16(at + 8, Endian.little);
        final unit = view.getUint16(at + 14, Endian.little);
        if (!down || unit == 0) continue;
        for (var r = 0; r < (repeat < 1 ? 1 : repeat); r++) {
          _appendUnit(text, unit);
        }
      } else if (type == _bufferSizeEvent) {
        if (text.isNotEmpty) units.add(BytesUnit(text));
        text = <int>[];
        final (columns, rows) = _windowSize(
          view.getInt16(at + 4, Endian.little),
          view.getInt16(at + 6, Endian.little),
        );
        units.add(ResizeUnit(columns, rows));
      }
    }
    if (text.isNotEmpty) units.add(BytesUnit(text));
    return units;
  }

  void _appendUnit(List<int> out, int unit) {
    if (unit >= 0xd800 && unit <= 0xdbff) {
      _highSurrogate = unit;
      return;
    }
    var codePoint = unit;
    if (unit >= 0xdc00 && unit <= 0xdfff) {
      final high = _highSurrogate;
      _highSurrogate = null;
      if (high == null) return;
      codePoint = 0x10000 + ((high - 0xd800) << 10) + (unit - 0xdc00);
    } else {
      _highSurrogate = null;
    }
    out.addAll(utf8.encode(String.fromCharCode(codePoint)));
  }

  /// The visible window size; the record's buffer size when it cannot be
  /// read.
  (int, int) _windowSize(int bufferColumns, int bufferRows) {
    if (_k.screenBufferInfo(_output, _info) == 0) {
      return (bufferColumns, bufferRows);
    }
    final v = ByteData.sublistView(_info.asTypedList(22));
    final left = v.getInt16(10, Endian.little);
    final top = v.getInt16(12, Endian.little);
    final right = v.getInt16(14, Endian.little);
    final bottom = v.getInt16(16, Endian.little);
    return (right - left + 1, bottom - top + 1);
  }

  @override
  (int, int)? takeResize() => null;

  @override
  WaitResult waitForInput(Duration? timeout) {
    // Stop first: when both are signalled the lower index wins.
    _handles[0] = signals.stopEvent;
    _handles[1] = _input;
    final ms = timeout == null
        ? _infinite
        : (timeout.inMicroseconds + 999) ~/ 1000;
    final r = _k.waitForMultiple(2, _handles, 0, ms);
    if (r == _waitTimeout) return WaitResult.timeout;
    if (r == _waitObject0 + 1) return WaitResult.input;
    return WaitResult.stop;
  }

  @override
  void send(List<InputToken> batch) => _send(batch);

  @override
  int takeAcks() {
    var n = 0;
    while (_k.waitForSingle(signals.credit, 0) == _waitObject0) {
      n++;
    }
    return n;
  }

  @override
  int waitForCredit() {
    _handles[0] = signals.stopEvent;
    _handles[1] = signals.credit;
    final r = _k.waitForMultiple(2, _handles, 0, _infinite);
    if (r != _waitObject0 + 1) return -1;
    return 1 + takeAcks();
  }
}
