/// Drives a [ClientModel] with tree events and answers its `result` reads
/// like the engine, for the transcript and card tests.
library;

import 'package:kehai/src/tui/clipboard/clipboard_routes.dart';
import 'package:kehai/src/tui/input/events.dart';
import 'package:kehai/src/tui/model/client_model.dart';
import 'package:kehai/src/tui/safe_text.dart';
import 'package:kehai/src/tui/view/dock_layout.dart';

import 'client_support.dart';

/// The step key of [turn].
String stepKey(int turn) => 's-${turn.toString().padLeft(8, '0')}';

/// A model at [columns]×[rows], its clock, and the reads it sent.
final class TreeRig {
  TreeRig({
    this.columns = 100,
    this.rows = 30,
    this.clipboard = const NoClipboard(),
  });

  final int columns;
  final int rows;
  final ClipboardRoute clipboard;
  final clock = TestClock();
  late final ClientModel model = ClientModel(
    idBase: 't',
    clock: clock.call,
    columns: columns,
    rows: rows,
    clipboard: clipboard,
  );
  int _offset = 1;

  /// Every `result` command the model sent, in order.
  final List<Map<String, Object?>> reads = [];

  /// The ids of reads answered.
  final Set<Object?> answered = {};

  /// The reads not yet answered, oldest first.
  List<Map<String, Object?>> get open => [
    for (final read in reads)
      if (!answered.contains(read['id'])) read,
  ];

  /// Every other command the model sent.
  final List<Map<String, Object?>> commands = [];

  void _take(List<Effect> effects) {
    for (final effect in effects) {
      if (effect case SendCommand(:final command)) {
        (command['type'] == 'result' ? reads : commands).add(command);
      }
    }
  }

  /// Applies [event].
  /// Takes the commands of [effects]: reads apart from the rest.
  void take(List<Effect> effects) => _take(effects);

  void event(Map<String, Object?> event) => _take(model.applyEvent(event));

  /// A snapshot of [tree] at [turn].
  void snapshot(Map<String, Object?> tree, {int turn = 1}) => event({
    'type': 'snapshot',
    'offset': _offset++,
    'turn': turn,
    'tree': tree,
  });

  /// One committed record.
  void update(String path, String op, Object? value, {int turn = 1}) => event({
    'type': 'update',
    'offset': _offset++,
    'record': {'turn': turn, 'path': path, 'op': op, 'value': value},
  });

  /// A streamed text delta of the step at [turn].
  void stream(int turn, String delta) =>
      event({'type': 'stream', 'turn': turn, 'kind': 'text', 'delta': delta});

  /// `resync`.
  void resync() => event({'type': 'resync'});

  /// A key or other input event.
  void input(InputEvent event) => _take(model.handle(event));

  /// Scrolls [rows] up (positive) or down (negative).
  void scroll(int rows) => _take(model.scrollBy(rows));

  /// Scrolls to the first row.
  void top() => _take(model.scrollToTop());

  /// Moves the clock to [time] and wakes the model.
  void at(Duration time) {
    clock.now = time;
    _take(model.tick());
  }

  /// Answers [read] with lines of [content] (1-based) from its `from`, at
  /// most its `lines` (or [count]) and, like the engine, no more than
  /// 64 KiB of JSON-encoded ASCII lines.
  void reply(Map<String, Object?> read, List<String> content, {int? count}) {
    final total = content.length;
    final asked = read['from']! as int;
    final from = asked < 0 ? (total + asked + 1).clamp(1, total) : asked;
    final want = count ?? read['lines']! as int;
    final lines = <String>[];
    var used = 2;
    for (var i = from; i <= total && lines.length < want; i++) {
      final cost = content[i - 1].length + 2 + (lines.isEmpty ? 0 : 1);
      if (used + cost > 65536 && lines.isNotEmpty) break;
      used += cost;
      lines.add(content[i - 1]);
    }
    replyWith(read, from: from, total: total, lines: lines);
  }

  /// Answers [read] with exactly [lines] from [from].
  void replyWith(
    Map<String, Object?> read, {
    required int from,
    required int total,
    required List<String> lines,
    bool cut = false,
  }) {
    answered.add(read['id']);
    event({
      'type': 'reply',
      'to': read['id'],
      'ok': true,
      'from': from,
      'last': from + lines.length - 1,
      'total': total,
      'cut': cut,
      'lines': lines,
    });
  }

  /// Answers open reads from [contents] by handle, oldest first, until no
  /// read [only] accepts is open, calling [each] after every answer.
  /// Returns the number answered.
  int serve(
    Map<String, List<String>> contents, {
    bool Function(Map<String, Object?> read)? only,
    void Function()? each,
  }) {
    var count = 0;
    while (true) {
      final next = open.where(only ?? (_) => true).firstOrNull;
      if (next == null) return count;
      reply(next, contents[next['handle']]!);
      count++;
      each?.call();
    }
  }

  /// Refuses [read] with [message].
  void error(Map<String, Object?> read, String message) {
    answered.add(read['id']);
    event({'type': 'error', 'to': read['id'], 'message': message});
  }

  /// The transcript's rows as drawn, top to bottom, blank rows left out.
  List<String> get shown => [
    for (final row in frameOf(model).rows)
      if (row.kind == RowKind.transcript && row.runs.isNotEmpty)
        rowText(row.runs),
  ];

  /// The transcript's whole text, rows joined by line feeds.
  String get text => shown.join('\n');
}

/// A tree with one exchange `x-00000001` holding [steps] and [calls].
Map<String, Object?> treeOf({
  String prompt = 'go',
  String exchangeState = 'running',
  Map<String, Object?> steps = const {},
  Map<String, Object?> calls = const {},
  Map<String, Object?>? exchanges,
}) => {
  'body': {
    'exchanges':
        exchanges ??
        {
          'x-00000001': {
            'request': 'r0',
            'prompt': prompt,
            'state': exchangeState,
            'first': 1,
          },
        },
    'steps': steps,
    'calls': calls,
  },
  'meta': <String, Object?>{},
};

/// A step of exchange [exchange] in [state] with [output] entries.
Map<String, Object?> step({
  String exchange = 'x-00000001',
  String state = 'completed',
  List<Object?>? output,
  List<Object?>? steers,
}) => {
  'exchange': exchange,
  'state': state,
  'output': ?output,
  'steers': ?steers,
};

/// A call output entry for call [key].
Map<String, Object?> callEntry(String key) => {
  'type': 'call',
  'call': key,
  'callId': key,
  'name': 'bash',
  'arguments': '{}',
};

/// A text output entry.
Map<String, Object?> textEntry(String text) => {'type': 'text', 'text': text};

/// A call node.
Map<String, Object?> call({
  String tool = 'bash',
  Object? input = const {'command': 'dart test'},
  String status = 'settled',
  String? envelope = 'ok',
  String? summary,
  String? handle,
  String? reason,
}) => {
  'tool': tool,
  'input': input,
  'status': status,
  'envelope': ?envelope,
  'summary': ?summary,
  'reason': ?reason,
  if (handle != null) 'result': {'handle': handle, 'complete': true},
};
