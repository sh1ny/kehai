/// The fullscreen client's loop: engine events and input go through the
/// model, and every change is laid out and drawn (design D1, D5).
library;

import 'dart:async';
import 'dart:io';

import 'package:nocterm/nocterm.dart' show ValueListenable, VoidCallback;

import '../../client/engine_process.dart';
import '../clipboard/clipboard_routes.dart';
import '../input/events.dart';
import '../keys/newline_keys.dart';
import '../model/client_model.dart';
import '../view/dock_layout.dart';
import '../view/screen_view.dart';
import 'terminal_session.dart';

/// Runs the fullscreen client over [engine] until it exits, and returns the
/// exit code.
///
/// [input] is the decoded terminal input and [backend] the terminal the
/// session draws on. [clock] is the client clock the model reads.
/// [restoreInput] runs once when the session stops. [onWritten] sees each
/// frame once the terminal has been written. Copies go through [clipboard];
/// [shutdownGuard] bounds how long shutdown waits for a copy's helper.
Future<int> runFullscreenClient({
  required EngineLink engine,
  required Stream<InputEvent> input,
  required KehaiBackend backend,
  required StringSink err,
  Duration Function()? clock,
  Set<NewlineKey>? qualifiedNewlines,
  void Function()? restoreInput,
  void Function(ScreenFrame)? onWritten,
  ClipboardRoute clipboard = const NoClipboard(),
  Future<void> Function()? shutdownGuard,
}) async {
  final size = backend.getSize();
  _FullscreenClient? client;
  final model = ClientModel(
    idBase: '$pid',
    qualifiedNewlines: qualifiedNewlines,
    clock: clock,
    columns: size.width.toInt(),
    rows: size.height.toInt(),
    clipboard: clipboard,
    outputLost: () => client?._outputLost(),
  );
  final frame = FrameValue(layoutScreen(model.screenInput()));
  final TerminalSession session;
  try {
    session = await TerminalSession.start(
      backend,
      root: ScreenView(frame),
      restoreInput: restoreInput,
    );
  } on Object catch (e) {
    err.writeln('cannot start the terminal: $e');
    engine.kill();
    return 1;
  }
  return (client = _FullscreenClient(
    engine,
    input,
    err,
    model,
    frame,
    session,
    onWritten,
    shutdownGuard ?? () => Future<void>.delayed(const Duration(seconds: 1)),
  )).run();
}

final class _FullscreenClient {
  _FullscreenClient(
    this.engine,
    this.input,
    this.err,
    this.model,
    this.frame,
    this.session,
    this.onWritten,
    this.shutdownGuard,
  );

  final EngineLink engine;
  final Stream<InputEvent> input;
  final StringSink err;
  final ClientModel model;
  final FrameValue frame;
  final TerminalSession session;
  final void Function(ScreenFrame)? onWritten;
  final Future<void> Function() shutdownGuard;

  final _result = Completer<int>();
  StreamSubscription<Map<String, Object?>>? _events;
  StreamSubscription<InputEvent>? _input;
  Timer? _tick;
  Timer? _readWake;
  Timer? _more;
  ScreenFrame? _reported;
  var _exiting = false;
  String? _fatal;

  Future<int> run() async {
    _events = engine.events.listen(
      _onEvent,
      onDone: () => unawaited(_engineDone()),
    );
    _input = input.listen(_onInput);
    // The working row's elapsed time moves once a second while a turn runs.
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (model.workingText != null) _publish();
    });
    _publish();
    return _result.future;
  }

  void _publish() {
    if (_result.isCompleted) return;
    final next = layoutScreen(model.screenInput());
    frame.value = next;
    _armReadWake();
    // Wrapping and search work go on a slice a frame.
    if (model.needsFrame) {
      _more ??= Timer(Duration.zero, () {
        _more = null;
        _publish();
      });
    }
    // Frames coalesce: the frame written is the one published last, and
    // each is reported once.
    session.afterNextFrame(() {
      final drawn = frame.value;
      if (identical(drawn, _reported)) return;
      _reported = drawn;
      onWritten?.call(drawn);
      _apply(model.frameWritten(drawn));
    });
  }

  /// Wakes the model when a refused card read may be sent again.
  void _armReadWake() {
    _readWake?.cancel();
    final delay = model.readDelay;
    if (delay == null) return;
    _readWake = Timer(delay, () {
      _apply(model.tick());
      _publish();
    });
  }

  /// The terminal output was given up: shut down with a nonzero status.
  void _outputLost() {
    _fatal ??= 'terminal output failed';
    unawaited(_finish(1));
  }

  void _onEvent(Map<String, Object?> event) {
    if (event['type'] == 'fatal') {
      _fatal = '${event['message']}';
      unawaited(_finish(1));
      return;
    }
    _apply(model.applyEvent(event));
    _publish();
  }

  void _onInput(InputEvent event) {
    if (event is ResizeEvent) session.handle(event);
    _apply(model.handle(event));
    _publish();
  }

  void _apply(List<Effect> effects) {
    for (final effect in effects) {
      switch (effect) {
        case SendCommand(:final command):
          if (!_exiting) engine.send(command);
        case ExitClient():
          unawaited(_exit());
      }
    }
  }

  Future<void> _exit() async {
    if (_exiting) return;
    _exiting = true;
    await engine.closeInput();
  }

  Future<void> _engineDone() async {
    final code = await engine.exitCode;
    if (_result.isCompleted) return;
    if (!_exiting && _fatal == null) _fatal = 'engine exited ($code)';
    await _finish(_fatal != null || code != 0 ? 1 : 0);
  }

  /// Leaves the alternate screen, then prints the failure, if any, to
  /// standard error.
  Future<void> _finish(int code) async {
    if (_result.isCompleted) return;
    _tick?.cancel();
    _readWake?.cancel();
    _more?.cancel();
    await _input?.cancel();
    final notes = model.copier.shutdown(shutdownGuard());
    try {
      await session.stop();
    } finally {
      if (_fatal case final message?) err.writeln(message);
      for (final note in await notes) {
        err.writeln(note);
      }
      if (code != 0 && !_exiting) engine.kill();
      unawaited(_events?.cancel());
      if (!_result.isCompleted) _result.complete(code);
    }
  }
}

/// The frame the screen draws.
final class FrameValue extends ValueListenable<ScreenFrame> {
  FrameValue(this._value);

  ScreenFrame _value;
  final _listeners = <VoidCallback>[];

  @override
  ScreenFrame get value => _value;

  set value(ScreenFrame next) {
    if (identical(next, _value)) return;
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
