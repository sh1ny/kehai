/// A client model with prompts, timed keys and written frames, for the
/// Esc, Ctrl+C, dock and answer tests.
library;

import 'package:kehai/src/tui/input/events.dart';
import 'package:test/test.dart';
import 'package:kehai/src/tui/model/client_model.dart';
import 'package:kehai/src/tui/view/dock_layout.dart';

import 'client_support.dart';
import 'tree_rig.dart';

export 'tree_rig.dart' show treeOf, step, stepKey, callEntry, call;

/// The rig: a [TreeRig] whose keys carry their acquisition time.
final class PromptRig {
  PromptRig({int columns = 80, int rows = 24})
    : tree = TreeRig(columns: columns, rows: rows);

  final TreeRig tree;

  ClientModel get model => tree.model;

  /// Commands sent, other than `result` reads.
  List<Map<String, Object?>> get commands => tree.commands;

  /// The commands of one type.
  List<Map<String, Object?>> sent(String type) => [
    for (final c in commands)
      if (c['type'] == type) c,
  ];

  /// The `answer` commands sent.
  List<Map<String, Object?>> get answers => sent('answer');

  /// The `interrupt` commands sent.
  int get interrupts => sent('interrupt').length;

  /// Moves the clock to [ms].
  void at(int ms) => tree.clock.now = Duration(milliseconds: ms);

  int get now => tree.clock.now.inMilliseconds;

  /// Lays out a frame and reports it written now.
  ScreenFrame frame() {
    final drawn = frameOf(model);
    tree.take(model.frameWritten(drawn, tree.clock.now));
    return drawn;
  }

  /// Draws the prompt and waits out the arming delay.
  void arm() {
    frame();
    at(now + 300);
  }

  /// Opens the detail view, writes frames paging it through every target
  /// row, closes it, and waits out the new arming delay.
  void inspect() {
    ctrlO();
    var drawn = frame();
    for (var i = 0; i < 1000 && drawn.detailTo < drawn.targetRows; i++) {
      pageDown();
      drawn = frame();
    }
    expect(drawn.detailTo, drawn.targetRows);
    ctrlO();
    arm();
  }

  /// [event] acquired at [ms] (now when not given).
  void key(KeyEvent event, {int? ms, bool afterStall = false}) => tree.input(
    KeyEvent(
      event.key,
      char: event.char,
      shift: event.shift,
      alt: event.alt,
      ctrl: event.ctrl,
      time: Duration(milliseconds: ms ?? now),
      afterStall: afterStall,
    ),
  );

  void enter({int? ms}) => key(const KeyEvent(Key.enter), ms: ms);
  void esc({int? ms}) => key(const KeyEvent(Key.escape), ms: ms);
  void ctrlC() => key(const KeyEvent(Key.char, char: 'c', ctrl: true));
  void ctrlO() => key(const KeyEvent(Key.char, char: 'o', ctrl: true));
  void up() => key(const KeyEvent(Key.up));
  void down() => key(const KeyEvent(Key.down));
  void left() => key(const KeyEvent(Key.left));
  void right() => key(const KeyEvent(Key.right));
  void pageDown() => key(const KeyEvent(Key.pageDown));
  void digit(int n, {int? ms}) => key(KeyEvent(Key.char, char: '$n'), ms: ms);

  /// Types [text] one character at a time.
  void type(String text) {
    for (final c in text.split('')) {
      key(KeyEvent(Key.char, char: c));
    }
  }

  void event(Map<String, Object?> event) => tree.event(event);

  /// Opens a permission prompt.
  void permission(
    String key,
    String tool,
    Map<String, Object?> input, {
    List<String> choices = const ['allow', 'deny'],
    Map<String, Object?>? grant,
  }) => event({
    'type': 'prompt',
    'item': {
      'key': key,
      'kind': 'permission',
      'tool': tool,
      'input': input,
      'choices': choices,
      'grant': ?grant,
    },
  });

  /// Opens a `bash` prompt for [argv] offering a session grant.
  void bash(
    String key,
    List<String> argv, {
    int proposed = 2,
    String program = '/usr/bin/dart',
    String directory = '/srv/src/kehai',
    String? command,
    bool full = false,
    Map<String, Object?> extra = const {},
  }) => permission(
    key,
    'bash',
    {'command': command ?? argv.join(' '), ...extra},
    choices: const ['allow', 'allow-session', 'deny'],
    grant: {
      'kind': 'prefix',
      'argv': argv,
      'proposed': proposed,
      'program': program,
      'directory': directory,
      if (full) 'table': 'full',
    },
  );

  /// Opens a question.
  void question(
    String key,
    String text, {
    List<String> choices = const [],
    bool allowText = false,
  }) => event({
    'type': 'prompt',
    'item': {
      'key': key,
      'kind': 'question',
      'tool': 'ask',
      'input': {'question': text},
      'choices': choices,
      'allow_text': allowText,
    },
  });

  void withdraw(String key) => event({'type': 'withdraw', 'key': key});

  /// The engine accepts the answer to [key].
  void answerAccepted(String key) =>
      event({'type': 'reply', 'to': 'answer', 'ok': true, 'key': key});

  /// The engine refuses the answer in flight.
  void answerRefused(String message) =>
      event({'type': 'error', 'to': 'answer', 'message': message});

  void interruptReplied({bool running = true}) => event({
    'type': 'reply',
    'to': 'interrupt',
    'ok': true,
    'running': running,
  });

  void interruptFailed(String message) =>
      event({'type': 'error', 'to': 'interrupt', 'message': message});

  /// Starts a running turn.
  void runTurn() => tree.snapshot(treeOf());

  /// The dock's choice rows.
  List<String> get choices => frameOf(model).texts(RowKind.choice);
}

/// The choice row that holds the `session` choice.
String sessionRow(List<String> choiceRows) =>
    choiceRows.firstWhere((row) => row.contains(' session'));
