import 'package:kehai/src/session/record.dart';
import 'package:kehai/src/session/tree.dart';
import 'package:kehai/src/tui/input/events.dart';
import 'package:kehai/src/tui/keys/newline_keys.dart';
import 'package:kehai/src/tui/model/client_model.dart';

const kib = 1024;
const mib = 1024 * 1024;

/// A model whose request ids are `rt_1`, `rt_2`, ...
ClientModel newModel({Set<NewlineKey>? qualified}) =>
    ClientModel(idBase: 't', qualifiedNewlines: qualified);

/// Text of [bytes] ASCII bytes, in lines of 64.
String filler(int bytes, {String fill = 'x'}) {
  final out = StringBuffer();
  for (var i = 0; i < bytes; i++) {
    out.write(i % 64 == 63 ? '\n' : fill);
  }
  return out.toString();
}

/// Feeds [events] to [model], collecting the effects.
List<Effect> feed(ClientModel model, List<InputEvent> events) => [
  for (final e in events) ...model.handle(e),
];

/// One key per character of [text].
List<InputEvent> typed(String text) => [
  for (final c in text.split(''))
    c == '\n'
        ? const KeyEvent(Key.enter, shift: true)
        : KeyEvent(Key.char, char: c),
];

/// [text] arriving as one typed-text event: large typed drafts without a
/// key event per character.
KeyEvent typedAtOnce(String text) => KeyEvent(Key.char, char: text);

const enter = KeyEvent(Key.enter);
const shiftEnter = KeyEvent(Key.enter, shift: true);
const ctrlJ = KeyEvent(Key.char, char: 'j', ctrl: true);
const ctrlC = KeyEvent(Key.char, char: 'c', ctrl: true);
const altM = KeyEvent(Key.char, char: 'm', alt: true);
const altE = KeyEvent(Key.char, char: 'e', alt: true);
const up = KeyEvent(Key.up);
const down = KeyEvent(Key.down);
const left = KeyEvent(Key.left);
const backspace = KeyEvent(Key.backspace);

PasteEvent paste(String text) => PasteEvent(text);

/// The commands among [effects] of [type].
List<Map<String, Object?>> sent(List<Effect> effects, [String? type]) => [
  for (final e in effects)
    if (e is SendCommand && (type == null || e.command['type'] == type))
      e.command,
];

/// A session tree built from records.
final class TreeBuilder {
  final SessionTree _tree = SessionTree();
  var _turn = 0;

  int get turn => _turn;

  void set(String path, Object? value) => _tree.apply(
    JournalRecord(turn: ++_turn, path: path, op: Op.set, value: value),
  );

  /// A finished exchange with [prompt] or [command], from request [request].
  void exchange(
    String key,
    String request, {
    String prompt = '',
    Map<String, Object?>? command,
    String state = 'done',
  }) {
    set('body/exchanges/$key', {
      'request': request,
      'prompt': prompt,
      'command': ?command,
      'state': state,
      'first': ++_turn,
    });
    set('meta/requests/$request', {
      'type': 'submit',
      'state': state == 'running' ? 'admitted' : 'completed',
      if (state != 'running') 'outcome': {'exchange': key, 'state': state},
    });
  }

  Map<String, Object?> snapshot() => {
    'type': 'snapshot',
    'offset': 0,
    'turn': _turn,
    'tree': _tree.toJson(),
  };
}

/// A snapshot of an empty session.
Map<String, Object?> emptySnapshot() => TreeBuilder().snapshot();

var _offset = 1000;

/// An `update` setting [path] to [value].
Map<String, Object?> update(String path, Object? value, {String op = 'set'}) =>
    {
      'type': 'update',
      'offset': ++_offset,
      'record': {'turn': _offset, 'path': path, 'op': op, 'value': value},
    };

/// The engine's admission reply for [id], starting [exchange].
Map<String, Object?> admitted(String id, [String? exchange]) => {
  'type': 'reply',
  'to': id,
  'ok': true,
  'state': 'admitted',
  'exchange': ?exchange,
};

/// The updates for exchange [key] of request [id] starting with [prompt].
List<Map<String, Object?>> exchangeStarts(
  String key,
  String id,
  String prompt,
) => [
  update('body/exchanges/$key', {
    'request': id,
    'prompt': prompt,
    'state': 'running',
    'first': _offset,
  }),
  update('meta/requests/$id', {'type': 'submit', 'state': 'admitted'}),
];

/// The updates ending request [id]'s exchange [key] with [state].
List<Map<String, Object?>> exchangeEnds(
  String key,
  String id, {
  String state = 'done',
}) => [
  update('body/exchanges/$key', {'state': state}, op: 'merge'),
  update('meta/requests/$id', {
    'state': 'completed',
    'outcome': {'exchange': key, 'state': state},
  }, op: 'merge'),
];

/// Applies [events] to [model], collecting the effects.
List<Effect> apply(ClientModel model, List<Map<String, Object?>> events) => [
  for (final e in events) ...model.applyEvent(e),
];

/// Submits [text] from an empty draft and has the engine admit it and run
/// its exchange [key]; returns the submit's request id.
String startTurn(ClientModel model, String text, {String key = 'x-00000001'}) {
  model.draft.replace(text);
  final submit = sent(model.handle(enter), 'submit').single;
  final id = submit['id']! as String;
  apply(model, [...exchangeStarts(key, id, text), admitted(id, key)]);
  return id;
}

/// Submits [text] and lets its exchange finish `done`.
String completeTurn(ClientModel model, String text, String key) {
  final id = startTurn(model, text, key: key);
  apply(model, exchangeEnds(key, id));
  return id;
}
