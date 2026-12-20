/// The POSIX side of the input reader (design D4): `poll` and `read` on
/// standard input, a stop pipe, a credit pipe and a resize wake pipe, all
/// through libc.
library;

import 'dart:developer';
import 'dart:ffi';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import 'events.dart';
import 'reader.dart';

const _pollIn = 0x1;
const _eintr = 4;
const _oNonblock = 0x800;
const _oCloexec = 0x80000;
const _tiocgwinsz = 0x5413;
const _readSize = 4096;

typedef _PollC = Int32 Function(Pointer<Uint8>, Uint64, Int32);
typedef _Poll = int Function(Pointer<Uint8>, int, int);
typedef _ReadC = IntPtr Function(Int32, Pointer<Uint8>, IntPtr);
typedef _Read = int Function(int, Pointer<Uint8>, int);
typedef _IoctlC = Int32 Function(Int32, UnsignedLong, Pointer<Uint16>);
typedef _Ioctl = int Function(int, int, Pointer<Uint16>);
typedef _PipeC = Int32 Function(Pointer<Int32>, Int32);
typedef _Pipe = int Function(Pointer<Int32>, int);
typedef _CloseC = Int32 Function(Int32);
typedef _Close = int Function(int);

/// libc calls the POSIX reader uses.
final class _Libc {
  _Libc()
    : poll = _lib.lookupFunction<_PollC, _Poll>('poll'),
      read = _lib.lookupFunction<_ReadC, _Read>('read'),
      write = _lib.lookupFunction<_ReadC, _Read>('write'),
      ioctl = _lib.lookupFunction<_IoctlC, _Ioctl>('ioctl'),
      pipe2 = _lib.lookupFunction<_PipeC, _Pipe>('pipe2'),
      close = _lib.lookupFunction<_CloseC, _Close>('close'),
      errno = _lib
          .lookupFunction<Pointer<Int32> Function(), Pointer<Int32> Function()>(
            '__errno_location',
          );

  static final _lib = DynamicLibrary.process();

  final _Poll poll;
  final _Read read;
  final _Read write;
  final _Ioctl ioctl;
  final _Pipe pipe2;
  final _Close close;
  final Pointer<Int32> Function() errno;
}

/// The pipes shared by the main isolate and the reader isolate. Plain file
/// descriptors, so the record can be sent to the reader.
final class PosixReaderPipes {
  const PosixReaderPipes({
    required this.stopRead,
    required this.stopWrite,
    required this.creditRead,
    required this.creditWrite,
    required this.wakeRead,
    required this.wakeWrite,
  });

  /// Creates the three non-blocking pipes.
  factory PosixReaderPipes.create() {
    final libc = _Libc();
    final fds = calloc<Int32>(2);
    try {
      (int, int) make() {
        if (libc.pipe2(fds, _oNonblock | _oCloexec) != 0) {
          throw StateError('cannot create the input reader pipes');
        }
        return (fds[0], fds[1]);
      }

      final stop = make();
      final credit = make();
      final wake = make();
      return PosixReaderPipes(
        stopRead: stop.$1,
        stopWrite: stop.$2,
        creditRead: credit.$1,
        creditWrite: credit.$2,
        wakeRead: wake.$1,
        wakeWrite: wake.$2,
      );
    } finally {
      calloc.free(fds);
    }
  }

  final int stopRead;
  final int stopWrite;
  final int creditRead;
  final int creditWrite;
  final int wakeRead;
  final int wakeWrite;

  /// Tells the reader to stop.
  void stop() => _poke(stopWrite);

  /// Gives the reader credit for one more batch.
  void ack() => _poke(creditWrite);

  /// Wakes the reader for a resize. A pending wake is one byte: a write that
  /// finds the pipe non-empty or full changes nothing (D3).
  void wake() => _poke(wakeWrite);

  void _poke(int fd) {
    final libc = _Libc();
    final byte = calloc<Uint8>();
    try {
      libc.write(fd, byte, 1);
    } finally {
      calloc.free(byte);
    }
  }

  /// Closes every pipe end.
  void close() {
    final libc = _Libc();
    for (final fd in [
      stopRead,
      stopWrite,
      creditRead,
      creditWrite,
      wakeRead,
      wakeWrite,
    ]) {
      libc.close(fd);
    }
  }
}

/// [ReaderPort] over standard input and [PosixReaderPipes].
final class PosixReaderPort implements ReaderPort {
  PosixReaderPort(this.pipes, this._send, {this.inputFd = 0});

  final PosixReaderPipes pipes;
  final int inputFd;
  final void Function(List<InputToken>) _send;
  final _libc = _Libc();
  final _buffer = calloc<Uint8>(_readSize);
  // Four `struct pollfd` (int fd, short events, short revents).
  final _fds = calloc<Uint8>(32);
  final _size = calloc<Uint16>(4);
  var _stopped = false;

  /// Frees native memory. Pipes belong to the main isolate.
  void dispose() {
    calloc
      ..free(_buffer)
      ..free(_fds)
      ..free(_size);
  }

  @override
  Duration now() => Duration(microseconds: Timeline.now);

  @override
  bool get resizeInRecords => false;

  int _pollFds(List<int> fds, int timeoutMs) {
    final view = ByteData.sublistView(_fds.asTypedList(32));
    for (var i = 0; i < fds.length; i++) {
      view.setInt32(i * 8, fds[i], Endian.host);
      view.setInt16(i * 8 + 4, _pollIn, Endian.host);
      view.setInt16(i * 8 + 6, 0, Endian.host);
    }
    while (true) {
      final n = _libc.poll(_fds, fds.length, timeoutMs);
      if (n >= 0) return n;
      if (_libc.errno().value != _eintr) {
        throw StateError('poll failed on terminal input');
      }
    }
  }

  bool _ready(int index) =>
      ByteData.sublistView(_fds.asTypedList(32))
          .getInt16(index * 8 + 6, Endian.host) !=
      0;

  bool _drain(int fd) {
    var any = false;
    while (_libc.read(fd, _buffer, _readSize) > 0) {
      any = true;
    }
    return any;
  }

  @override
  bool inputEmpty() {
    if (_stopped) return true;
    // A stop request ends reading even under continuous input.
    _pollFds([inputFd, pipes.stopRead], 0);
    return _ready(1) || !_ready(0);
  }

  @override
  List<ReadUnit> read() {
    final n = _libc.read(inputFd, _buffer, _readSize);
    if (n <= 0) {
      // End of input or an error: the terminal is gone.
      _stopped = true;
      return const [];
    }
    return [BytesUnit(Uint8List.fromList(_buffer.asTypedList(n)))];
  }

  @override
  (int, int)? takeResize() {
    if (_pollFds([pipes.wakeRead], 0) == 0) return null;
    if (!_drain(pipes.wakeRead)) return null;
    if (_libc.ioctl(1, _tiocgwinsz, _size) != 0) return null;
    return (_size[1], _size[0]);
  }

  @override
  WaitResult waitForInput(Duration? timeout) {
    if (_stopped) return WaitResult.stop;
    final ms = timeout == null ? -1 : (timeout.inMicroseconds + 999) ~/ 1000;
    final n = _pollFds([inputFd, pipes.stopRead, pipes.wakeRead], ms);
    if (n == 0) return WaitResult.timeout;
    if (_ready(1)) return WaitResult.stop;
    if (_ready(0)) return WaitResult.input;
    return WaitResult.resize;
  }

  @override
  void send(List<InputToken> batch) => _send(batch);

  @override
  int takeAcks() {
    var n = 0;
    while (true) {
      final r = _libc.read(pipes.creditRead, _buffer, _readSize);
      if (r <= 0) return n;
      n += r;
    }
  }

  @override
  int waitForCredit() {
    while (true) {
      _pollFds([pipes.creditRead, pipes.stopRead], -1);
      if (_ready(1)) return -1;
      final n = takeAcks();
      if (n > 0) return n;
    }
  }
}
