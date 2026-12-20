/// Starts nocterm's binding directly, without `runApp` (design D1).
///
/// `runApp` would wrap the app in a debug overlay that takes Ctrl+G, and in
/// a development build open a loopback log server and write its port file
/// under the user's home. The session builds the binding itself over
/// [KehaiBackend] and attaches the root component; nocterm schedules frames
/// on its own, so no event loop is run here.
library;

import 'dart:async';

import 'package:nocterm/nocterm.dart' hide Key, MouseEvent;

import '../input/events.dart';

/// The smallest window the client lays out: 60 columns by 12 rows.
const Size minimumWindow = Size(60, 12);

/// The warning drawn below [minimumWindow].
const windowTooSmall = 'window too small (60×12 minimum)';

/// The terminal backend the binding draws through.
///
/// Input never reaches nocterm: Kehai's reader and decoder own it, so the
/// input stream the binding requires never delivers anything. Resizes come
/// from the decoder's resize events through [resized].
final class KehaiBackend implements TerminalBackend {
  KehaiBackend({required this.write, required this.size});

  /// Writes to the terminal.
  final void Function(String) write;

  /// The current window size.
  final Size Function() size;

  final _resizes = StreamController<Size>.broadcast(sync: true);

  /// Tells the binding the window has a new size.
  void resized(Size newSize) => _resizes.add(newSize);

  @override
  void writeRaw(String data) => write(data);

  @override
  Size getSize() => size();

  @override
  bool get supportsSize => true;

  @override
  Stream<List<int>>? get inputStream => const Stream<List<int>>.empty();

  @override
  Stream<Size>? get resizeStream => _resizes.stream;

  // Signals are Kehai's to handle (an independent SIGINT is Ctrl+C).
  @override
  Stream<void>? get shutdownStream => null;

  // The terminal mode is Kehai's: the Linux backend and the Windows console
  // mode set and restore it.
  @override
  void enableRawMode() {}

  @override
  void disableRawMode() {}

  @override
  bool get isAvailable => true;

  // Kehai's shutdown owns the exit.
  @override
  void requestExit([int exitCode = 0]) {}

  @override
  void notifySizeChanged(Size newSize) {}

  @override
  void dispose() {
    unawaited(_resizes.close());
  }
}

/// A running fullscreen session.
final class TerminalSession {
  TerminalSession._(this._backend, this._binding, this._size, this._restore);

  final KehaiBackend _backend;
  final _KehaiBinding _binding;
  final _SizeValue _size;
  final void Function()? _restore;
  var _stopped = false;

  /// Starts the binding over [backend] and draws the first frame.
  /// [root] is the component drawn, a stub when null; [restoreInput] runs
  /// once when the session stops.
  static Future<TerminalSession> start(
    KehaiBackend backend, {
    Component? root,
    void Function()? restoreInput,
  }) async {
    final binding = _KehaiBinding(Terminal(backend));
    final size = _SizeValue(backend.getSize());
    final session = TerminalSession._(backend, binding, size, restoreInput);
    try {
      binding.initialize();
      binding.attachRootComponent(root ?? _Root(size));
      binding.drawFirstFrame();
    } on Object {
      await session.stop();
      rethrow;
    }
    return session;
  }

  /// Runs [body] in a session and stops the session when [body] completes,
  /// fails, or raises an error no caller handles. The returned future
  /// completes with [body]'s result or the first such error.
  static Future<void> run(
    KehaiBackend backend,
    Future<void> Function(TerminalSession) body, {
    void Function()? restoreInput,
  }) {
    final done = Completer<void>();
    TerminalSession? session;
    Future<void> finish(Object? error, StackTrace? stack) async {
      if (done.isCompleted) return;
      try {
        await session?.stop();
      } on Object {
        // The first error is the one reported.
      }
      if (done.isCompleted) return;
      if (error == null) {
        done.complete();
      } else {
        done.completeError(error, stack);
      }
    }

    runZonedGuarded(() async {
      session = await start(backend, restoreInput: restoreInput);
      await body(session!);
      await finish(null, null);
    }, (error, stack) => unawaited(finish(error, stack)));
    return done.future;
  }

  /// Calls [callback] once the next frame has been written.
  void afterNextFrame(void Function() callback) {
    if (_stopped) return;
    _binding.addPostFrameCallback((_) => callback());
    _binding.scheduleFrame();
  }

  /// Applies one input event. Only resizes act at this stage; the router
  /// takes the rest.
  void handle(InputEvent event) {
    if (_stopped) return;
    if (event case ResizeEvent(:final columns, :final rows)) {
      final size = Size(columns.toDouble(), rows.toDouble());
      _backend.resized(size);
      _size.value = size;
    }
  }

  /// Restores the terminal: nocterm leaves the alternate screen and shows
  /// the cursor, then the input mode is restored. Runs once.
  Future<void> stop() async {
    if (_stopped) return;
    _stopped = true;
    try {
      _binding.shutdown();
    } finally {
      _backend.dispose();
      _restore?.call();
    }
  }
}

final class _KehaiBinding extends TerminalBinding {
  _KehaiBinding(super.terminal);

  /// Draws the first frame now rather than on nocterm's frame timer.
  void drawFirstFrame() => executeFrame();
}

final class _SizeValue extends ValueListenable<Size> {
  _SizeValue(this._value);

  Size _value;
  final _listeners = <VoidCallback>[];

  @override
  Size get value => _value;

  set value(Size next) {
    if (next.width == _value.width && next.height == _value.height) return;
    _value = next;
    for (final listener in List.of(_listeners)) {
      listener();
    }
  }

  @override
  void addListener(VoidCallback listener) => _listeners.add(listener);

  @override
  void removeListener(VoidCallback listener) => _listeners.remove(listener);
}

final class _Root extends StatelessComponent {
  const _Root(this.size);

  final _SizeValue size;

  @override
  Component build(BuildContext context) => ValueListenableBuilder<Size>(
    valueListenable: size,
    builder: (context, size, _) {
      final small =
          size.width < minimumWindow.width ||
          size.height < minimumWindow.height;
      return Column(
        children: [
          Expanded(
            child: small
                ? const Center(child: Text(windowTooSmall))
                : const Text('kehai'),
          ),
          const Text(' '),
        ],
      );
    },
  );
}
