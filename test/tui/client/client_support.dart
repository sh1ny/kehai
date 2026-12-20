import 'dart:async';
import 'dart:isolate';

import 'package:kehai/src/client/engine_process.dart';
import 'package:kehai/src/tui/app/terminal_session.dart';
import 'package:kehai/src/tui/input/events.dart';
import 'package:kehai/src/tui/model/client_model.dart';
import 'package:kehai/src/tui/app/fullscreen_client.dart';
import 'package:kehai/src/tui/view/dock_layout.dart';
import 'package:kehai/src/tui/view/screen_view.dart';
import 'package:nocterm/nocterm.dart' show NoctermTester, Size;

/// The sequences that enter and leave the alternate screen.
const enterAlt = '\x1b[?1049h';
const leaveAlt = '\x1b[?1049l';

/// An engine the test drives: it sends what the test emits and records the
/// commands the client sends.
final class FakeEngine implements EngineLink {
  final _events = StreamController<Map<String, Object?>>();
  final _exit = Completer<int>();
  final sent = <Map<String, Object?>>[];

  void emit(Map<String, Object?> event) => _events.add(event);

  /// Ends the engine's output with exit [code].
  void end([int code = 0]) {
    if (!_exit.isCompleted) _exit.complete(code);
    unawaited(_events.close());
  }

  @override
  Stream<Map<String, Object?>> get events => _events.stream;

  @override
  void send(Map<String, Object?> command) => sent.add(command);

  @override
  Future<void> closeInput() async => end();

  @override
  Future<int> get exitCode => _exit.future;

  @override
  void kill() => end(-1);
}

/// A terminal that records every byte written to it.
final class RecordingTerminal {
  final out = StringBuffer();
  var size = const Size(80, 24);
  late final backend = KehaiBackend(write: out.write, size: () => size);
}

/// Waits until [done] holds. Frames come from nocterm's own timers; the
/// deadline is only a hang guard.
Future<void> until(bool Function() done) async {
  final guard = Stopwatch()..start();
  while (!done()) {
    if (guard.elapsed > const Duration(seconds: 20)) {
      throw StateError('condition not reached');
    }
    await Future<void>.delayed(const Duration(milliseconds: 1));
  }
}

/// A clock the test moves.
final class TestClock {
  var now = Duration.zero;
  Duration call() => now;
}

/// A model at [columns]×[rows] on [clock].
ClientModel sizedModel(int columns, int rows, {TestClock? clock}) =>
    ClientModel(
      idBase: 't',
      clock: (clock ?? TestClock()).call,
      columns: columns,
      rows: rows,
    );

/// The frame [model] would draw.
ScreenFrame frameOf(ClientModel model) => layoutScreen(model.screenInput());

/// Opens a permission prompt for [tool] with [input].
void openPermission(
  ClientModel model,
  String tool,
  Map<String, Object?> input, {
  String key = 'call-1',
  List<String> choices = const ['allow', 'allow-session', 'deny'],
}) {
  model.applyEvent({
    'type': 'prompt',
    'item': {
      'key': key,
      'kind': 'permission',
      'tool': tool,
      'input': input,
      'choices': choices,
    },
  });
}

/// Opens a question with [choices].
void openQuestion(
  ClientModel model,
  String question,
  List<String> choices, {
  String key = 'call-q',
}) {
  model.applyEvent({
    'type': 'prompt',
    'item': {
      'key': key,
      'kind': 'question',
      'tool': 'ask',
      'input': {'question': question, 'choices': choices},
      'choices': choices,
    },
  });
}

/// Starts a running turn in [model]'s mirror.
void runTurn(ClientModel model) {
  model.applyEvent({
    'type': 'snapshot',
    'offset': 1,
    'turn': 1,
    'tree': {
      'body': {
        'exchanges': {
          'x-00000001': {
            'request': 'r0',
            'prompt': 'go',
            'state': 'running',
            'first': 1,
          },
        },
      },
      'meta': <String, Object?>{},
    },
  });
}

/// Queues [count] messages: a first submit goes out, then each Enter
/// queues while it is pending.
void queueMessages(ClientModel model, int count) {
  model.draft.replace('first');
  model.handle(const KeyEvent(Key.enter));
  for (var i = 1; i <= count; i++) {
    model.draft.replace('queued message $i');
    model.handle(const KeyEvent(Key.enter));
  }
}

/// The cells nocterm's test binding painted: (character, reverse) per
/// cell, row by row.
typedef Painted = List<List<(String, bool)>>;

/// Paints [frame] with nocterm's test binding at [columns]×[rows].
Future<Painted> paint(ScreenFrame frame, int columns, int rows) async {
  final tester = await NoctermTester.create(
    size: Size(columns.toDouble(), rows.toDouble()),
  );
  try {
    await tester.pumpComponent(FrameRows(frame));
    final state = tester.terminalState;
    return [
      for (var y = 0; y < rows; y++)
        [
          for (var x = 0; x < columns; x++)
            (state.getCellAt(x, y)!.char, state.getCellAt(x, y)!.style.reverse),
        ],
    ];
  } finally {
    tester.dispose();
  }
}

/// [length] cells of row [y] from column [x] on.
List<(String, bool)> cells(Painted painted, int x, int y, int length) =>
    painted[y].sublist(x, x + length);

/// The bytes a session writes for [frame] after a blank first frame, drawn
/// in a fresh isolate (nocterm starts one binding per isolate).
Future<String> emittedFor(ScreenFrame frame) => Isolate.run(() async {
  final terminal = RecordingTerminal()
    ..size = Size(frame.columns.toDouble(), frame.rows.length.toDouble());
  final blank = layoutScreen(
    ScreenInput(columns: frame.columns, rows: frame.rows.length, status: ''),
  );
  final value = FrameValue(blank);
  final session = await TerminalSession.start(
    terminal.backend,
    root: ScreenView(value),
  );
  final before = terminal.out.length;
  var written = false;
  value.value = frame;
  session.afterNextFrame(() => written = true);
  await until(() => written);
  final out = terminal.out.toString().substring(before);
  await session.stop();
  return out;
});

/// The text [emitted] draws: the renderer's own cursor moves and SGR
/// sequences removed. Any ESC left is one the content carried.
String drawnText(String emitted) =>
    emitted.replaceAll(RegExp(r'\x1b\[[0-9;?]*[A-Za-z]'), '');
