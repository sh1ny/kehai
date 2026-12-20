/// A client with a running turn, for the queue, steer and dismissal tests.
library;

import 'package:kehai/src/tui/input/events.dart';
import 'package:kehai/src/tui/model/client_model.dart';
import 'package:kehai/src/tui/view/dock_layout.dart';
import 'package:test/test.dart';

import '../input/composer_support.dart'
    show TreeBuilder, admitted, emptySnapshot, exchangeEnds, exchangeStarts;
import '../input/composer_support.dart' as support show update;
import 'prompt_rig.dart';

export '../input/composer_support.dart'
    show TreeBuilder, admitted, emptySnapshot, exchangeEnds, exchangeStarts;

const kib = 1024;
const mib = 1024 * 1024;

/// [bytes] ASCII bytes of one repeated character.
String bytesOf(int bytes, [String fill = 'x']) => fill * bytes;

/// Twelve lines whose first starts with [first]: a paste that collapses.
String twelveLines(String first) =>
    [first, for (var i = 1; i < 12; i++) 'line $i'].join('\n');

final class SteerRig {
  SteerRig({int columns = 80, int rows = 24, bool empty = true})
    : prompt = PromptRig(columns: columns, rows: rows) {
    if (empty) event(emptySnapshot());
  }

  final PromptRig prompt;

  ClientModel get model => prompt.model;

  /// The id of the submit the turn runs, once [start] ran.
  late String turn;

  void event(Map<String, Object?> event) => prompt.event(event);

  void update(String path, Object? value, {String op = 'set'}) =>
      event(support.update(path, value, op: op));

  List<Map<String, Object?>> sent(String type) => prompt.sent(type);
  List<Map<String, Object?>> get submits => sent('submit');
  List<Map<String, Object?>> get steers => sent('steer');
  List<Map<String, Object?>> get dismisses => sent('dismiss');

  String get draft => model.draft.text;
  String? get notice => model.notice;

  /// Replaces the draft with [text], as typing it would.
  void write(String text) => model.draft.replace(text);

  /// Presses [event], acquired at [ms] (now when not given), and returns
  /// its effects; the commands among them are recorded.
  List<Effect> press(KeyEvent event, {int? ms}) {
    final effects = model.handle(
      KeyEvent(
        event.key,
        char: event.char,
        shift: event.shift,
        alt: event.alt,
        ctrl: event.ctrl,
        time: Duration(milliseconds: ms ?? prompt.now),
      ),
    );
    prompt.tree.take(effects);
    return effects;
  }

  List<Effect> enter({int? ms}) => press(const KeyEvent(Key.enter), ms: ms);
  List<Effect> altM({int? ms}) =>
      press(const KeyEvent(Key.char, char: 'm', alt: true), ms: ms);
  void altUp() => press(const KeyEvent(Key.up, alt: true));
  void altU() => press(const KeyEvent(Key.char, char: 'u', alt: true));
  void esc() => press(const KeyEvent(Key.escape));
  void ctrlC() => press(const KeyEvent(Key.char, char: 'c', ctrl: true));
  List<Effect> ctrlD() =>
      press(const KeyEvent(Key.char, char: 'd', ctrl: true));
  void home() => press(const KeyEvent(Key.home));
  void char(String c) => press(KeyEvent(Key.char, char: c));
  void type(String text) => text.split('').forEach(char);
  void paste(String text) => prompt.tree.input(PasteEvent(text));
  void resize(int columns, int rows) =>
      prompt.tree.input(ResizeEvent(columns, rows));

  /// Moves the clock to [ms].
  void at(int ms) => prompt.at(ms);

  /// Sends steers until the budget holds [total] bytes with an empty
  /// draft and queue; a turn must be running.
  void pad(int total) {
    while (model.budgetUsed < total) {
      final used = model.budgetUsed;
      final room = total - used - (used > 0 ? 2 : 0);
      final chunk = room < 900 * kib ? room : 900 * kib;
      write(bytesOf(chunk, 'p'));
      altM();
    }
    expect(model.budgetUsed, total);
  }

  /// A `select` goes out; its reply is pending.
  void select() => prompt.tree.take(model.select(model: 'gpt-6.1-sol'));

  void selectRefused(String message) =>
      event({'type': 'error', 'to': 'select', 'message': message});

  /// Writes [text] and presses Enter.
  void queue(String text) {
    write(text);
    enter();
  }

  /// Submits [text] and lets exchange [key] start running.
  String start(String text, {String key = 'x-00000001'}) {
    write(text);
    enter();
    final id = submits.last['id']! as String;
    for (final e in exchangeStarts(key, id, text)) {
      event(e);
    }
    event(admitted(id, key));
    turn = id;
    return id;
  }

  /// The watched submit [id]'s exchange [key] ends with [state].
  void end({String key = 'x-00000001', String? id, String state = 'done'}) {
    for (final e in exchangeEnds(key, id ?? turn, state: state)) {
      event(e);
    }
  }

  /// The id of the last steer sent.
  String get lastSteer => steers.last['id']! as String;

  void reply(String id, {String state = 'admitted', String? reason}) => event({
    'type': 'reply',
    'to': id,
    'ok': true,
    'state': state,
    'reason': ?reason,
  });

  void refuse(String id, String message) =>
      event({'type': 'error', 'to': id, 'message': message});

  /// The record of steer [id] with [text] for exchange [exchange].
  static Map<String, Object?> steerRecord(
    String text, {
    String exchange = 'x-00000001',
    String request = 'r0',
    int order = 1,
    String state = 'failed',
    String? reason = 'dropped: interrupted',
    bool dismissed = false,
  }) => {
    'type': 'steer',
    'state': state,
    'reason': ?reason,
    'dismissed': ?(dismissed ? true : null),
    'details': {
      'kind': 'steer',
      'exchange': exchange,
      'request': request,
      'text': text,
      'order': order,
    },
  };

  /// Steer [id] is recorded dropped with [reason].
  void dropped(String id, String text, {String reason = 'cancelled'}) => update(
    'meta/requests/$id',
    steerRecord(text, request: turn, reason: 'dropped: $reason'),
  );

  /// Steer [id] is recorded delivered by step [stepKey].
  void delivered(String id, String text, String stepKey) {
    update('body/steps/$stepKey', {
      'exchange': 'x-00000001',
      'state': 'completed',
      'steers': [
        {'request': id, 'text': text},
      ],
    });
    update(
      'meta/requests/$id',
      steerRecord(text, request: turn, state: 'completed', reason: null)
        ..['outcome'] = {'step': stepKey},
    );
  }

  /// Steer [id] with [text] is sent, admitted and then dropped, so its text
  /// returns to the draft carrying [id]'s own id.
  String returned(String text) {
    write(text);
    altM();
    final id = lastSteer;
    reply(id);
    dropped(id, text);
    expect(model.draftIds, contains(id));
    return id;
  }

  /// The reply to the dismissal in flight.
  void dismissReplied() {
    final id = model.dismissals.keys.single;
    event({'type': 'reply', 'to': id, 'ok': true});
  }

  /// The refusal of the dismissal in flight.
  void dismissRefused(String message) {
    final id = model.dismissals.keys.single;
    event({'type': 'error', 'to': id, 'message': message});
  }

  /// The request ids the `dismiss` commands named, in order.
  List<String> get dismissed => [
    for (final d in dismisses) d['request']! as String,
  ];

  /// A frame is drawn and written now.
  ScreenFrame frame() => prompt.frame();

  /// A resync followed by [tree]'s snapshot.
  void resync(TreeBuilder tree) {
    prompt.tree.resync();
    event(tree.snapshot());
  }
}

/// A snapshot tree with exchange `x-00000001` still running for [request].
TreeBuilder runningTree(String request, {String prompt = 'go'}) =>
    TreeBuilder()
      ..exchange('x-00000001', request, prompt: prompt, state: 'running');
