/// The fullscreen client's model (design D5): the tree mirror, the draft,
/// the queue, pending sends, recall and the dock notice.
///
/// It changes only through [ClientModel.handle], [ClientModel.applyEvent]
/// and the few calls a view or the client loop makes, and it answers with
/// effects for the caller to carry out. It does no I/O of its own and writes
/// no file: recall reads the pending sends and the mirror (design D20).
library;

import 'dart:convert';

import '../../client/mirror.dart';
import '../../rpc/protocol.dart' show maxLineBytes;
import '../../session/record.dart';
import '../input/events.dart';
import '../keys/key_map.dart';
import '../keys/newline_keys.dart';
import 'draft.dart';

/// What the model asks its caller to do.
sealed class Effect {
  const Effect();
}

/// Send [command] to the engine as one line.
final class SendCommand extends Effect {
  const SendCommand(this.command);

  final Map<String, Object?> command;

  @override
  String toString() => 'SendCommand(${command['type']})';
}

/// Leave the client.
final class ExitClient extends Effect {
  const ExitClient();
}

/// A layer drawn over the transcript.
sealed class Overlay {
  const Overlay();
}

/// `/help`.
final class HelpOverlay extends Overlay {
  const HelpOverlay(this.lines);

  final List<String> lines;
}

/// A client command's own view: `/model`, `/effort`, `/sense`, `/context`.
final class CommandOverlay extends Overlay {
  const CommandOverlay(this.name);

  final String name;
}

/// The names the client resolves itself; they shadow workspace commands.
const clientCommands = ['sense', 'context', 'model', 'effort', 'help', 'quit'];

/// The shared budget of the draft, queue, pending sends and cleared-draft
/// slot.
const draftBudgetBytes = 4 * 1024 * 1024;

/// The most steers the engine queues for one exchange.
const maxPendingSteers = 16;

/// Dock notices.
abstract final class Notices {
  static const pasteRefused = 'paste refused: draft limit is 4 MiB';
  static const draftLimit = 'draft limit is 4 MiB';
  static const draftFull = 'draft full';
  static const slotDiscarded = 'cleared draft discarded to make room';
  static const tooLargeToSend =
      'too large to send in one message (limit 1 MiB)';
  static const promptTooLarge = 'prompt too large to send (limit 1 MiB)';
  static const expandsAPaste = '; Alt+E expands a paste';
  static const steeringOpens = 'steering opens when the turn starts';
  static const tooManySteers = 'too many queued steers';

  static String shadowed(String name) =>
      '/$name is a client command here; the workspace command $name '
      'cannot run from this client';
}

/// A sent `submit` or `steer` whose outcome is not known yet.
final class PendingSend {
  PendingSend._(this.id, this.text, {required this.steer})
    : bytes = utf8Length(text);

  final String id;
  final String text;
  final int bytes;
  final bool steer;

  /// Whether its reply admitted it.
  bool admitted = false;

  /// The exchange a submit's reply named.
  String? exchange;

  /// Whether its text still counts against the budget: a steer until it is
  /// delivered or dropped, a submit until its exchange holds it.
  bool get counts => steer || !admitted;
}

final class _Recall {
  const _Recall(this.text, {this.shadows});

  final String text;

  /// The client command a recalled workspace command is named like.
  final String? shadows;
}

/// The engine command parse of a leading `/name` (design D7), giving the
/// arguments the engine would record for [text], or null when [text] is
/// no command.
String? commandArguments(String text, String name) {
  final prefix = '/$name';
  if (!text.startsWith(prefix)) return null;
  final rest = text.substring(prefix.length);
  if (rest.isNotEmpty && !_isSpace(rest.codeUnitAt(0))) return null;
  final newline = rest.indexOf('\n');
  final first = (newline < 0 ? rest : rest.substring(0, newline)).trim();
  final more = newline < 0 ? '' : rest.substring(newline + 1);
  if (more.isEmpty) return first;
  return first.isEmpty ? more : '$first\n$more';
}

bool _isSpace(int c) => c == 0x20 || c == 0x09 || c == 0x0a || c == 0x0d;

/// The invocation that parses back to [args] for command [name].
String commandInvocation(String name, String args) {
  if (args.isEmpty) return '/$name';
  final spaced = '/$name $args';
  if (commandArguments(spaced, name) == args) return spaced;
  return '/$name\n$args';
}

/// The fullscreen client's state.
final class ClientModel {
  /// A model whose request ids start `r<idBase>_`; [qualifiedNewlines] are
  /// the newline keys of the identified terminal, null when unidentified.
  ClientModel({required this.idBase, Set<NewlineKey>? qualifiedNewlines})
    : _qualified = qualifiedNewlines;

  final String idBase;
  final Set<NewlineKey>? _qualified;
  var _requests = 0;

  /// The engine's tree, as last sent.
  final TreeMirror mirror = TreeMirror();

  /// The composer's draft.
  final Draft draft = Draft();

  final List<String> _queue = [];
  int _queueBytes = 0;

  final Map<String, PendingSend> _pending = {};
  PendingSend? _submit;
  final Set<String> _handled = {};

  SavedDraft? _slot;
  String? _slotShadows;

  String? _shadows;
  int _shadowRevision = -1;

  int _recallIndex = -1;
  int _recallRevision = -1;

  bool _shiftEnterSeen = false;

  bool _selectionOutstanding = false;
  bool _selectionAccepted = false;
  bool _dispatchPending = false;

  /// The dock's notice, or null.
  String? notice;

  /// The open overlay, or null.
  Overlay? overlay;

  /// The queued messages, oldest first.
  List<String> get queue => List.unmodifiable(_queue);

  /// The sends whose outcome is not known yet, in send order.
  List<PendingSend> get pending => List.unmodifiable(_pending.values);

  /// The draft Ctrl+C last cleared, or null.
  String? get clearedDraft => _slot?.text;

  /// Whether the queue waits on a selection before it goes out.
  bool get dispatchPending => _dispatchPending;

  /// The bytes the budget counts now.
  int get budgetUsed {
    var used = draft.bytes + _queueJoinedBytes + (_slot?.bytes ?? 0);
    if (_queue.isNotEmpty && !draft.isEmpty) used += 2;
    for (final p in _pending.values) {
      if (p.counts) used += p.bytes;
    }
    return used;
  }

  int get _queueJoinedBytes =>
      _queue.isEmpty ? 0 : _queueBytes + 2 * (_queue.length - 1);

  /// The composer's newline hint.
  String get composerHint => newlineHint(
    _qualified ??
        {NewlineKey.ctrlJ, if (_shiftEnterSeen) NewlineKey.shiftEnter},
  );

  /// The `/help` text.
  List<String> get helpLines => [
    'Enter sends · $composerHint',
    'Client commands: ${clientCommands.map((c) => '/$c').join(' ')}',
    'These six names are reserved in this client: a workspace command '
        'with one of them cannot run from this client.',
  ];

  // Input.

  /// Applies one input event and returns the effects.
  List<Effect> handle(InputEvent event) {
    final layer = overlay == null ? InputLayer.composer : InputLayer.overlay;
    final routed = route(event, layer);
    if (routed == null) return const [];
    if (layer == InputLayer.overlay) {
      if (routed.action == KeyAction.escape) overlay = null;
      return const [];
    }
    if (event is KeyEvent &&
        routed.action == KeyAction.newline &&
        event.key == Key.enter &&
        event.shift) {
      _shiftEnterSeen = true;
    }
    return dispatch(routed);
  }

  /// Applies one named action and returns the effects.
  List<Effect> dispatch(RoutedAction action) {
    switch (action.action) {
      case KeyAction.insertText:
        _edit(action.text ?? '', Notices.draftLimit);
      case KeyAction.newline:
        _edit('\n', Notices.draftLimit);
      case KeyAction.paste:
        final text = action.text ?? '';
        _edit(text, Notices.pasteRefused, chip: isLargePaste(text));
      case KeyAction.pasteTooLarge:
        notice = Notices.pasteRefused;
      case KeyAction.deleteBackward:
        _changeDraft(draft.deleteBackward);
      case KeyAction.deleteForward:
        _changeDraft(draft.deleteForward);
      case KeyAction.wordLeft:
        draft.wordLeft();
      case KeyAction.wordRight:
        draft.wordRight();
      case KeyAction.deleteWordBackward:
        _changeDraft(draft.deleteWordBackward);
      case KeyAction.cursorLeft:
        draft.moveLeft();
      case KeyAction.cursorRight:
        draft.moveRight();
      case KeyAction.lineStart:
        draft.lineStart();
      case KeyAction.lineEnd:
        draft.lineEnd();
      case KeyAction.expandChip:
        draft.expandChipBeforeCursor();
      case KeyAction.historyUp:
        _up();
      case KeyAction.historyDown:
        _down();
      case KeyAction.cancel:
        _clear();
      case KeyAction.submit:
        return _enter();
      case KeyAction.steer:
        return _altM();
      case KeyAction.escape:
        overlay = null;
      default:
        break;
    }
    return const [];
  }

  void _changeDraft(bool Function() change) {
    if (change()) notice = null;
  }

  /// Inserts [s] at the cursor, refusing it whole past the budget.
  void _edit(String s, String refusal, {bool chip = false}) {
    if (s.isEmpty) return;
    if (!_room(utf8Length(s) + _queueDraftSeparator(), refusal)) return;
    draft.insert(s, chip: chip);
  }

  int _queueDraftSeparator() => _queue.isNotEmpty && draft.isEmpty ? 2 : 0;

  /// Whether [adding] bytes fit, emptying the cleared-draft slot first when
  /// that makes room; sets [refusal] when they do not.
  bool _room(int adding, String refusal) {
    if (budgetUsed + adding <= draftBudgetBytes) {
      notice = null;
      return true;
    }
    if (_slot != null) {
      _slot = null;
      _slotShadows = null;
      if (budgetUsed + adding <= draftBudgetBytes) {
        notice = Notices.slotDiscarded;
        return true;
      }
    }
    notice = refusal;
    return false;
  }

  // Ctrl+C, recall and restore.

  void _clear() {
    if (draft.isEmpty) return;
    _slot = draft.save();
    _slotShadows = _shadowActive ? _shadows : null;
    draft.clear();
    notice = null;
  }

  bool get _shadowActive =>
      _shadows != null && draft.revision == _shadowRevision;

  bool get _traversing => draft.revision == _recallRevision;

  void _up() {
    if (_traversing && draft.onFirstRow) {
      _recall(_recallIndex + 1);
      return;
    }
    if (draft.isEmpty) {
      final slot = _slot;
      if (slot != null) {
        draft.restore(slot);
        _slot = null;
        if (_slotShadows != null) _shade(_slotShadows!);
        _slotShadows = null;
        return;
      }
      _recall(0);
      return;
    }
    if (!draft.rowUp()) draft.home();
  }

  void _down() {
    if (_traversing && draft.onLastRow) {
      if (_recallIndex > 0) {
        _recall(_recallIndex - 1);
      } else {
        draft.clear();
        _recallRevision = -1;
      }
      return;
    }
    if (!draft.rowDown()) draft.lineEnd();
  }

  /// Recalls entry [index], newest first, replacing the draft.
  void _recall(int index) {
    final entries = _recallEntries();
    if (index < 0 || index >= entries.length) return;
    final entry = entries[index];
    final adding = utf8Length(entry.text) - draft.bytes;
    if (budgetUsed + adding > draftBudgetBytes) {
      notice = Notices.draftFull;
      return;
    }
    notice = null;
    draft.replace(entry.text);
    _recallIndex = index;
    _recallRevision = draft.revision;
    if (entry.shadows != null) _shade(entry.shadows!);
  }

  void _shade(String name) {
    _shadows = name;
    _shadowRevision = draft.revision;
  }

  /// Pending submits as sent, newest first, then the projection's
  /// exchanges, newest first, without those a pending submit started.
  List<_Recall> _recallEntries() {
    final out = <_Recall>[];
    final submits = [
      for (final p in _pending.values)
        if (!p.steer) p,
    ];
    for (final p in submits.reversed) {
      out.add(_Recall(p.text));
    }
    if (!mirror.isValid) return out;
    final exchanges = mirror.get('body/exchanges');
    if (exchanges is! Map) return out;
    final keys = exchanges.keys.whereType<String>().toList()..sort();
    for (final key in keys.reversed) {
      final node = exchanges[key];
      if (node is! Map) continue;
      final request = node['request'];
      if (request is String && _pending.containsKey(request)) continue;
      final recalled = _fromExchange(node);
      if (recalled != null) out.add(recalled);
    }
    return out;
  }

  _Recall? _fromExchange(Map<Object?, Object?> node) {
    final command = node['command'];
    if (command is Map) {
      final name = command['name'];
      final args = command['args'];
      if (name is String && args is String) {
        return _Recall(
          commandInvocation(name, args),
          shadows: clientCommands.contains(name) ? name : null,
        );
      }
    }
    final prompt = node['prompt'];
    if (prompt is! String) return null;
    // The engine strips one leading slash of `//`, so a literal prompt
    // starting with `/` gets one back.
    return _Recall(prompt.startsWith('/') ? '/$prompt' : prompt);
  }

  // Enter and Alt+M.

  /// The client command [text] names, or null.
  String? _clientCommand(String text) {
    if (text.startsWith('//')) return null;
    final match = RegExp(r'^/(\S+)').firstMatch(text);
    final name = match?[1];
    return name != null && clientCommands.contains(name) ? name : null;
  }

  /// Runs client command [name], consuming the draft.
  List<Effect> _runClientCommand(String name) {
    draft.clear();
    notice = null;
    switch (name) {
      case 'quit':
        return const [ExitClient()];
      case 'help':
        overlay = HelpOverlay(helpLines);
      default:
        overlay = CommandOverlay(name);
    }
    return const [];
  }

  /// The refusal for a recalled command shadowed by a client command, or
  /// null when the draft is not one.
  bool _refuseShadowed() {
    if (!_shadowActive) return false;
    notice = Notices.shadowed(_shadows!);
    return true;
  }

  String _withChipHint(String message) =>
      draft.hasChip ? '$message${Notices.expandsAPaste}' : message;

  List<Effect> _enter() {
    if (_refuseShadowed()) return const [];
    final text = draft.text;
    final command = _clientCommand(text);
    if (command != null) return _runClientCommand(command);
    if (text.trim().isEmpty) return const [];
    if (_submit != null || _dispatchPending) {
      _queue.add(text);
      _queueBytes += draft.bytes;
      draft.clear();
      notice = null;
      return const [];
    }
    final sent = _sendSubmit(text);
    if (sent == null) {
      notice = _withChipHint(Notices.promptTooLarge);
      return const [];
    }
    draft.clear();
    notice = null;
    return [sent];
  }

  List<Effect> _altM() {
    if (_refuseShadowed()) return const [];
    final command = _clientCommand(draft.text);
    if (command != null) return _runClientCommand(command);
    final submit = _submit;
    if (_dispatchPending) {
      if (draft.text.trim().isNotEmpty) {
        _queue.add(draft.text);
        _queueBytes += draft.bytes;
        draft.clear();
      }
      return const [];
    }
    if (submit == null) return _enter();
    final exchange = submit.exchange;
    if (!submit.admitted || exchange == null || !_running(exchange, submit)) {
      notice = Notices.steeringOpens;
      return const [];
    }
    final parts = [..._queue, if (draft.text.trim().isNotEmpty) draft.text];
    if (parts.isEmpty) return const [];
    if (_pending.values.where((p) => p.steer).length >= maxPendingSteers) {
      notice = Notices.tooManySteers;
      return const [];
    }
    final id = _nextId();
    final payload = parts.join('\n\n');
    final line = {
      'type': 'steer',
      'id': id,
      'text': payload,
      'exchange': exchange,
      'request': submit.id,
    };
    if (!_fits(line)) {
      notice = _withChipHint(Notices.tooLargeToSend);
      return const [];
    }
    _pending[id] = PendingSend._(id, payload, steer: true);
    _queue.clear();
    _queueBytes = 0;
    draft.clear();
    notice = null;
    return [SendCommand(line)];
  }

  bool _running(String exchange, PendingSend submit) {
    final node = mirror.get('body/exchanges/$exchange');
    return mirror.isValid &&
        node is Map &&
        node['request'] == submit.id &&
        node['state'] == 'running';
  }

  String _nextId() => 'r${idBase}_${++_requests}';

  bool _fits(Map<String, Object?> line) =>
      utf8Length(jsonEncode(line)) <= maxLineBytes;

  /// Sends [text] as a `submit`, or returns null when its line is too long.
  SendCommand? _sendSubmit(String text) {
    final id = _nextId();
    final line = {
      'type': 'submit',
      'id': id,
      'text': text,
      'turn': mirror.turn,
    };
    if (!_fits(line)) return null;
    final send = PendingSend._(id, text, steer: false);
    _pending[id] = send;
    _submit = send;
    return SendCommand(line);
  }

  /// Asks the engine for [model] or [effort]; the queue then waits for the
  /// reply to be drawn before an automatic dispatch (design D11).
  List<Effect> select({String? model, String? effort}) {
    _selectionOutstanding = true;
    _selectionAccepted = false;
    return [
      SendCommand({'type': 'select', 'model': ?model, 'effort': ?effort}),
    ];
  }

  /// A frame finished writing: an accepted selection is now drawn.
  List<Effect> frameWritten() {
    if (!_selectionAccepted) return const [];
    _selectionAccepted = false;
    _selectionOutstanding = false;
    if (!_dispatchPending) return const [];
    _dispatchPending = false;
    return _dispatchQueue();
  }

  // Engine events.

  /// Applies one engine event and returns the effects.
  List<Effect> applyEvent(Map<String, Object?> event) {
    switch (event['type']) {
      case 'snapshot':
        final offset = event['offset'];
        final turn = event['turn'];
        final tree = event['tree'];
        if (offset is int && turn is int && tree is Map<String, Object?>) {
          mirror.applySnapshot(offset, turn, tree);
        }
      case 'resync':
        mirror.invalidate();
        return const [];
      case 'update':
        _applyUpdate(event);
      case 'reply':
        _onReply(event);
      case 'error':
        _onError(event);
    }
    return _reconcile();
  }

  void _applyUpdate(Map<String, Object?> event) {
    final offset = event['offset'];
    final raw = event['record'];
    if (offset is! int || raw is! Map<String, Object?>) return;
    final turn = raw['turn'];
    final path = raw['path'];
    final op = Op.fromWire('${raw['op']}');
    if (turn is! int || path is! String || op == null) return;
    mirror.applyUpdate(
      offset,
      JournalRecord(turn: turn, path: path, op: op, value: raw['value']),
    );
  }

  void _onReply(Map<String, Object?> event) {
    final to = event['to'];
    if (to == 'select') {
      if (_selectionOutstanding) _selectionAccepted = true;
      return;
    }
    final send = _pending[to];
    if (send == null || event['state'] != 'admitted') return;
    send.admitted = true;
    final exchange = event['exchange'];
    if (exchange is String) send.exchange = exchange;
  }

  void _onError(Map<String, Object?> event) {
    final to = event['to'];
    if (to == 'select') {
      _selectionOutstanding = false;
      _selectionAccepted = false;
      if (_dispatchPending) {
        _dispatchPending = false;
        _returnQueue();
      }
      return;
    }
    final send = _pending.remove(to);
    if (send == null) return;
    if (identical(send, _submit)) {
      _submit = null;
      _returnQueue();
    }
    _returnToDraft(send.text);
  }

  /// Settles the watched submit once its reply admitted it and the mirror
  /// holds its request's outcome.
  List<Effect> _reconcile() {
    final submit = _submit;
    if (submit == null || !submit.admitted || !mirror.isValid) return const [];
    final request = mirror.get('meta/requests/${submit.id}');
    if (request is! Map) return const [];
    final state = request['state'];
    if (state != 'completed' && state != 'failed') return const [];
    if (!_handled.add(submit.id)) return const [];
    _pending.remove(submit.id);
    _submit = null;
    final outcome = request['outcome'];
    final done =
        state == 'completed' && outcome is Map && outcome['state'] == 'done';
    if (!done) {
      _returnQueue();
      return const [];
    }
    if (_queue.isEmpty) return const [];
    if (_selectionOutstanding) {
      _dispatchPending = true;
      return const [];
    }
    return _dispatchQueue();
  }

  /// Submits the queue joined by blank lines, or returns it to the draft
  /// with the size notice when its line is too long.
  List<Effect> _dispatchQueue() {
    if (_queue.isEmpty) return const [];
    final sent = _sendSubmit(_queue.join('\n\n'));
    if (sent == null) {
      _returnQueue();
      notice = _withChipHint(Notices.tooLargeToSend);
      return const [];
    }
    _queue.clear();
    _queueBytes = 0;
    return [sent];
  }

  void _returnQueue() {
    if (_queue.isEmpty) return;
    final text = _queue.join('\n\n');
    _queue.clear();
    _queueBytes = 0;
    _returnToDraft(text);
  }

  /// Puts returned [text] at the front of the draft; this ends traversal.
  void _returnToDraft(String text) {
    draft.prepend(text);
  }
}
