/// The fullscreen client's model (design D5): the tree mirror, the draft,
/// the queue, pending sends, recall and the dock notice.
///
/// It changes only through [ClientModel.handle], [ClientModel.applyEvent]
/// and the few calls a view or the client loop makes, and it answers with
/// effects for the caller to carry out. It does no I/O of its own and writes
/// no file: recall reads the pending sends and the mirror (design D20).
library;

import 'dart:collection';
import 'dart:convert';
import 'dart:developer' show Timeline;
import 'dart:math' as math;

import '../../client/mirror.dart';
import '../../client/prompt_state.dart';
import '../../client/render.dart' show argumentText, promptBody;
import '../../rpc/protocol.dart' show maxLineBytes;
import '../../session/record.dart';
import '../input/events.dart';
import '../keys/key_map.dart';
import '../keys/newline_keys.dart';
import '../clipboard/clipboard_routes.dart';
import '../clipboard/copier.dart';
import '../clipboard/selection_copy.dart';
import '../clipboard/text_copy.dart';
import '../safe_text.dart' show SafeKind, SafeRun, runColumns, safeRow, wrapRow;
import '../view/dock_layout.dart';
import 'draft.dart';
import 'result_loader.dart';
import 'search.dart';
import 'status_line.dart' hide columnsOf;
import 'transcript.dart';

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

/// A client command's own view: `/sense` and `/context`.
final class CommandOverlay extends Overlay {
  const CommandOverlay(this.name, [this.lines = const []]);

  final String name;

  /// The view's lines, drawn in place of the transcript.
  final List<String> lines;
}

/// The `/model` or `/effort` picker: Up and Down move, Enter picks.
final class PickerOverlay extends Overlay {
  PickerOverlay(this.name, this.options, this.index);

  /// `model` or `effort`.
  final String name;
  final List<String> options;
  int index;
}

/// The Alt+U list of undelivered steers, oldest first.
final class UndeliveredOverlay extends Overlay {
  UndeliveredOverlay();

  /// The selected entry.
  int selected = 0;
}

/// The active prompt's detail view: its whole target and preview.
final class DetailOverlay extends Overlay {
  DetailOverlay(this.key);

  /// The prompt it shows.
  final String key;

  /// The first row shown.
  int top = 0;
}

/// How long a drawn prompt waits before Enter, a number or Esc counts for
/// it (design D8).
const armingDelay = Duration(milliseconds: 300);

/// The names the client resolves itself; they shadow workspace commands.
const clientCommands = ['sense', 'context', 'model', 'effort', 'help', 'quit'];

/// The shared budget of the draft, queue, pending sends and cleared-draft
/// slot.
const draftBudgetBytes = 4 * 1024 * 1024;

/// The answer buffer's own allowance; only its bytes beyond it count
/// against [draftBudgetBytes] (design D8).
const answerAllowanceBytes = 64 * 1024;

/// The frames the arming log keeps (design D8).
const frameLogSize = 64;

/// The row a question that accepts text offers last.
const typeAnAnswer = 'type an answer';

/// The widest concealed-command notice that can be confirmed.
const concealedNoticeColumns = 60;

/// The most steers the engine queues for one exchange.
const maxPendingSteers = 16;

/// The rows one mouse wheel step scrolls.
const wheelRows = 3;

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
  static const waitingForAnswer = 'waiting for the previous answer';
  static const ctrlCExits = 'Ctrl+D or /quit exits';
  static const answerTooLarge = 'answer too large to send (limit 1 MiB)';
  static const answerLimit =
      'answer limit: 64 KiB, then the shared 4 MiB draft budget';
  static const scopeTooLong = 'scope too long to show; widen the terminal';
  static const cannotSteer = 'a command cannot steer; use //';
  static const sentAlone = 'a command is sent alone; wait for the turn to end';
  static const keptAlone = 'a command is kept alone; clear the draft first';
  static const keptAsText =
      'command kept as text: remove one / to run it alone';
  static const longCommand = 'long command name in paste; Alt+E expands it';
  static const copyIt = 'draft full: copy it with y';
  static const selectionPending = 'selection pending';
  static const selectionRefused = 'selection refused';
  static const queueReturned = 'selection refused; queue returned to the draft';
  static const modelAfterTurn = 'model can change after this turn';

  static String notDelivered(String reason) => 'steer not delivered: $reason';

  static String pasteStarts(String name) =>
      'paste starts /$name: Enter again runs it';

  static String shadowed(String name) =>
      '/$name is a client command here; the workspace command $name '
      'cannot run from this client';
}

/// A sent `submit` or `steer` whose outcome is not known yet.
final class PendingSend {
  PendingSend._(
    this.id,
    this.text, {
    required this.steer,
    required this.order,
    Iterable<String> ids = const [],
  }) : bytes = utf8Length(text) + (_reserves(text, steer: steer) ? 1 : 0),
       ids = {...ids};

  final String id;

  /// The text as sent.
  final String text;

  /// The bytes it holds in the budget: its text, and the slash it would get
  /// back at the front of the draft.
  final int bytes;
  final bool steer;

  /// Its place in send order, for texts returned to the draft.
  final int order;

  /// The returned steers it carries; each is dismissed when it is admitted.
  final Set<String> ids;

  static bool _reserves(String text, {required bool steer}) =>
      steer ? text.startsWith('/') : isCommandEntry(text);

  /// Whether its reply admitted it.
  bool admitted = false;

  /// The exchange a submit's reply named.
  String? exchange;

  /// Whether the user interrupted its exchange: its queue is never
  /// dispatched automatically.
  bool interrupted = false;

  /// Whether its text still counts against the budget: a steer until it is
  /// delivered or dropped, a submit until its exchange holds it.
  bool get counts => steer || !admitted;
}

/// One written frame in the arming log (design D8): when its write
/// finished, and the active prompt's choice and scope as it drew them.
final class _FrameMark {
  const _FrameMark(
    this.seq,
    this.at, {
    this.promptKey,
    this.selected,
    this.scope,
    this.scopeTooLong = false,
    this.notice,
    this.draftRevision,
  });

  final int seq;
  final Duration at;
  final String? promptKey;
  final int? selected;
  final String? scope;
  final bool scopeTooLong;

  /// The notice it drew whole, and the draft revision it drew.
  final String? notice;
  final int? draftRevision;
}

final class _Recall {
  const _Recall(this.text, {this.shadows});

  final String text;

  /// The client command a recalled workspace command is named like.
  final String? shadows;
}

/// The leading command name of [text]: one `/` and the characters up to
/// the first whitespace; null when [text] does not start that way.
String? leadingCommand(String text) {
  if (!text.startsWith('/') || text.startsWith('//')) return null;
  final match = RegExp(r'^/(\S+)').firstMatch(text);
  return match?[1];
}

/// Whether [text] is a command entry: it starts with one `/` and a name.
bool isCommandEntry(String text) => leadingCommand(text) != null;

/// The text the model reads for a draft or queue entry [text]: one slash
/// of a leading `//` is the escape.
String _literalOf(String text) =>
    text.startsWith('//') ? text.substring(1) : text;

/// A text going back to the front of the draft: a refused or dropped send
/// or a returned queue, kept in send order.
final class _Returned {
  const _Returned(this.order, this.literal, {this.command = false});

  final int order;

  /// The text as the model would read it.
  final String literal;

  /// Whether it is a command entry.
  final bool command;

  /// Its form at the front of the draft, alone when [alone].
  String front({required bool alone}) {
    if (command) return alone ? literal : '/$literal';
    return literal.startsWith('/') ? '/$literal' : literal;
  }
}

/// An undelivered steer from the snapshot, for the Alt+U list.
final class Undelivered {
  const Undelivered(this.id, this.text);

  final String id;
  final String text;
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
  ///
  /// [clock] is the client's clock; the arming delay, the working row's
  /// elapsed time and the copy deadlines read it. Copies go through
  /// [clipboard]; [outputLost] runs when the terminal output is given up.
  ///
  /// [runToken] is the run's 16 hex digits for read and dismiss ids;
  /// without one a random token is drawn. The default clock is the
  /// monotonic clock the input reader stamps segments with.
  ClientModel({
    required this.idBase,
    Set<NewlineKey>? qualifiedNewlines,
    Duration Function()? clock,
    this.columns = 80,
    this.rows = 24,
    this._clipboard = const NoClipboard(),
    this._outputLost,
    String? runToken,
  }) : _qualified = qualifiedNewlines,
       _clock = clock ?? _monotonicClock,
       runToken = runToken ?? _randomToken();

  /// The run's token in `c<run>-<n>` ids.
  final String runToken;
  var _commandIds = 0;

  static String _randomToken() {
    final random = math.Random.secure();
    return [for (var i = 0; i < 16; i++) random.nextInt(16).toRadixString(16)]
        .join();
  }

  static Duration _monotonicClock() => Duration(microseconds: Timeline.now);

  /// A fresh `c<run>-<n>` id for a `result` read or a `dismiss`.
  String _commandId() => 'c$runToken-${++_commandIds}';

  final ClipboardRoute _clipboard;
  final void Function()? _outputLost;

  /// The clipboard copier.
  late final Copier copier = Copier(
    route: _clipboard,
    clock: _clock,
    notice: (shown) => notice = shown,
    outputLost: _outputLost,
  );

  /// Raised by every resync: a copy taken before it is changed.
  int _generation = 0;

  late final _copySource = TranscriptCopySource(transcript, () => _generation);

  /// The cells a mouse drag started on and is over: block, row, column.
  (int, int, int)? _dragFrom;
  (int, int, int)? _dragTo;

  final Duration Function() _clock;

  /// The window size.
  int columns;
  int rows;

  /// The model and session the engine's `hello` named; the model and
  /// effort follow accepted `select` replies.
  String? modelName;
  String? session;

  /// The effort in force for the next exchange.
  String? effort;

  /// The models and efforts `hello` listed.
  List<String> models = const [];
  List<String> efforts = const [];

  /// The workspace path `hello` named.
  String? workspace;

  /// The sensorium cap `hello` named.
  int? sensoriumCap;

  /// The compaction status last applied, and its `(selection, offset)`.
  Map<String, Object?>? compaction;
  (int, int)? _statusPair;

  /// The model and effort the running exchange started with.
  String? _turnModel;
  String? _turnEffort;

  /// When this client saw each exchange start, and how long those it also
  /// saw end took.
  final Map<String, Duration> _exchangeStarted = {};
  final Map<String, Duration> _exchangeElapsed = {};

  /// The engine's prompts: the active one and those waiting behind it.
  final PromptState prompts = PromptState();
  int _selected = 0;
  bool _targetFits = true;

  /// The active prompt's first written frame in the current arming epoch.
  ({int seq, Duration at})? _firstDrawn;

  /// The written frames, newest last, at most [frameLogSize].
  final ListQueue<_FrameMark> _frames = ListQueue();
  var _frameSeq = 0;

  /// The target rows written detail-view frames have drawn, for one
  /// prompt, revision and width.
  ({String key, int revision, int columns})? _seenOf;
  final Set<int> _seenRows = {};
  var _seenTotal = 0;

  /// The words a command session grant covers, for the active prompt.
  int? _prefix;

  /// The prompt key whose `answer` is in flight: the one answer slot.
  String? _answerSlot;

  /// Whether an `interrupt` is in flight.
  bool _interruptInFlight = false;

  /// The `dismiss` commands in flight, by id: the steer each dismisses.
  final Map<String, String> _dismissals = {};

  /// The prompt whose answer editor is open, and the answer buffer.
  String? _answering;

  /// The answer being typed; the draft stays set aside meanwhile.
  final Draft answer = Draft();

  bool _shuttingDown = false;
  String? _unsentAnswer;

  Duration? _runningSince;

  final String idBase;
  final Set<NewlineKey>? _qualified;
  var _requests = 0;

  /// The engine's tree, as last sent.
  final TreeMirror mirror = TreeMirror();

  /// The `result` reads of card output.
  late final ResultLoader loader = ResultLoader(
    clock: _clock,
    newId: _commandId,
  );

  /// The transcript, built from [mirror] and the stream.
  late final Transcript transcript = Transcript(
    loader: loader,
    blocks: () => blocksOf(
      mirror,
      streams: _streams,
      elapsed: _elapsed,
      exchangeElapsed: _exchangeElapsed,
    ),
  );

  /// The transcript search, over the same blocks.
  late final TranscriptSearch search = TranscriptSearch(
    () => transcript.blocks,
  );

  /// Whether the search bar is open.
  bool searchOpen = false;

  /// The scroll position when the search opened.
  ScrollMark? _searchMark;

  /// Streamed text by step turn, until the step commits.
  final Map<int, String> _streams = {};

  /// Between a `resync` and its snapshot; after it, deltas of turns up to
  /// the snapshot's turn are dropped, since their start was lost.
  bool _gapOpen = false;
  int _gapThrough = -1;

  /// When this client saw each call start, and the time it saw each take.
  final Map<String, Duration> _callStarted = {};
  final Map<String, Duration> _elapsed = {};

  /// The composer's draft.
  final Draft draft = Draft();

  final List<String> _queue = [];
  int _queueBytes = 0;

  final Map<String, PendingSend> _pending = {};
  PendingSend? _submit;
  final Set<String> _handled = {};

  /// The order counter shared by sends and queues (returned texts keep it).
  var _order = 0;

  /// The queue's place in send order, set by its first entry.
  int _queueOrder = 0;

  /// The returned steers the draft and the queue carry.
  final Set<String> _draftIds = {};
  final Set<String> _queueIds = {};

  /// The texts returned since the draft was last edited, in send order,
  /// the code units they take at the draft's front, and the draft
  /// revision after the last of them.
  final List<_Returned> _returns = [];
  int _frontLength = 0;
  int _returnRevision = -1;

  /// Steers acted on this run (restored, dismissed or with a `dismiss`
  /// owed or sent): never listed again in this run.
  final Set<String> _acted = {};

  /// Dismissals waiting for the one in flight, in order.
  final List<String> _dismissWaiting = [];

  /// Whether the engine's command input has closed: nothing more is sent.
  bool _inputClosed = false;

  /// The snapshot's undelivered steers, oldest first.
  final List<Undelivered> _undelivered = [];

  /// The input event being handled, for checks that need its time.
  InputEvent? _event;

  SavedDraft? _slot;
  String? _slotShadows;

  String? _shadows;
  int _shadowRevision = -1;

  int _recallIndex = -1;
  int _recallRevision = -1;

  bool _shiftEnterSeen = false;

  /// A `select` was sent and its outcome is not drawn yet.
  bool _selectionOutstanding = false;

  /// The outstanding `select`'s reply or refusal was applied.
  bool _selectionReplied = false;

  bool _dispatchPending = false;

  /// The draft revision an Enter waits to send at, while a selection is
  /// outstanding.
  int? _waitingEnter;

  /// The refusal notice a frame must draw before what waits on it moves.
  String? _selectionNotice;

  /// The dock's notice, or null.
  String? notice;

  /// The open overlay, or null.
  Overlay? overlay;

  /// The queued messages, oldest first.
  List<String> get queue => List.unmodifiable(_queue);

  /// The queue rows: each steer not yet listed by a step reads `steering`,
  /// then the queued messages.
  List<String> get queueRows => [
    for (final p in _pending.values)
      if (p.steer) 'steering · ${p.text}',
    ..._queue,
  ];

  /// The sends whose outcome is not known yet, in send order.
  List<PendingSend> get pending => List.unmodifiable(_pending.values);

  /// The draft Ctrl+C last cleared, or null.
  String? get clearedDraft => _slot?.text;

  /// Whether the queue waits on a selection before it goes out.
  bool get dispatchPending => _dispatchPending;

  /// The bytes the budget counts now.
  int get budgetUsed {
    var used =
        (_slot?.bytes ?? 0) +
        math.max<int>(0, answer.bytes - answerAllowanceBytes);
    // The parts that can end up joined in the draft, with the blank lines
    // between them.
    var parts = 0;
    void part(int bytes) {
      used += bytes;
      parts++;
    }

    for (final p in _pending.values) {
      if (p.counts) part(p.bytes);
    }
    if (_queue.isNotEmpty) part(_queueJoinedBytes + _queueReserve);
    if (!draft.isEmpty) part(draft.bytes);
    return used + 2 * math.max(0, parts - 1);
  }

  int get _queueJoinedBytes =>
      _queue.isEmpty ? 0 : _queueBytes + 2 * (_queue.length - 1);

  /// The slash a queued command gets back in front of other text.
  int get _queueReserve =>
      _queue.length == 1 && isCommandEntry(_queue.single) ? 1 : 0;

  /// Whether parts other than the draft hold text.
  bool get _otherParts =>
      _queue.isNotEmpty || _pending.values.any((p) => p.counts);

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
    _event = event;
    final effects = [..._handle(event), ..._afterInput(), ..._viewEffects()];
    _event = null;
    return effects;
  }

  List<Effect> _handle(InputEvent event) {
    if (event case ResizeEvent(:final columns, :final rows)) {
      resize(columns, rows);
      return const [];
    }
    final layer = this.layer;
    if (event is MouseEvent &&
        event.action != MouseAction.wheelUp &&
        event.action != MouseAction.wheelDown) {
      if (layer == InputLayer.composer) _mouse(event);
      return const [];
    }
    final routed = route(event, layer);
    if (routed == null) return const [];
    if (routed.action == KeyAction.cancel) return _ctrlC();
    if (layer == InputLayer.tooSmall) return const [];
    if (routed.action == KeyAction.escape) return _esc(event);
    if (layer == InputLayer.overlay) return _overlayAction(routed);
    if (layer == InputLayer.prompt) return _promptAction(routed, event);
    if (searchOpen) return _searchAction(routed);
    if (_answering != null) return _answerAction(routed, event);
    if (event is KeyEvent &&
        routed.action == KeyAction.newline &&
        event.key == Key.enter &&
        event.shift) {
      _shiftEnterSeen = true;
    }
    return dispatch(routed);
  }

  /// The layer that owns input now.
  InputLayer get layer {
    if (tooSmall) return InputLayer.tooSmall;
    if (overlay != null) return InputLayer.overlay;
    if (_answering != null) return InputLayer.composer;
    if (prompts.active != null) return InputLayer.prompt;
    return InputLayer.composer;
  }

  /// Whether the ordinary composer owns input: no overlay, no prompt and no
  /// answer editor.
  bool get _composerOwns =>
      overlay == null && _answering == null && prompts.active == null;

  /// Whether the answer editor is open.
  bool get answering => _answering != null;

  /// Whether an `answer` or an `interrupt` is in flight.
  bool get answerInFlight => _answerSlot != null;
  bool get interruptInFlight => _interruptInFlight;

  /// The `dismiss` commands in flight, by id.
  Map<String, String> get dismissals => Map.unmodifiable(_dismissals);

  /// Whether a turn runs: the newest exchange is running or the watched
  /// submit has no outcome yet.
  bool get _turnRunning => _runningSince != null || _submit != null;

  /// Whether the window is below the minimum.
  bool get tooSmall => columns < minimumColumns || rows < minimumRows;

  /// The window has a new size.
  void resize(int columns, int rows) {
    this.columns = columns;
    this.rows = rows;
  }

  void _closeOverlay() {
    // Closing an overlay over a prompt starts a new arming epoch.
    _firstDrawn = null;
    overlay = null;
  }

  /// Keys while an overlay is open: Ctrl+O closes the detail view, and the
  /// detail view scrolls.
  List<Effect> _overlayAction(RoutedAction action) {
    final open = overlay;
    if (open is UndeliveredOverlay) {
      _undeliveredAction(open, action);
      return const [];
    }
    if (open is PickerOverlay) return _pickerAction(open, action);
    if (open is! DetailOverlay) return const [];
    final room = rows - 1;
    final prompt = dockPrompt;
    final content = prompt == null ? 0 : detailRowsOf(prompt, columns);
    switch (action.action) {
      case KeyAction.detailOrFold:
        _closeOverlay();
        return const [];
      case KeyAction.selectPrevious || KeyAction.lineUp:
        open.top -= 1;
      case KeyAction.selectNext || KeyAction.lineDown:
        open.top += 1;
      case KeyAction.pageUp:
        open.top -= math.max(1, room - 1);
      case KeyAction.pageDown:
        open.top += math.max(1, room - 1);
      case KeyAction.scrollTop:
        open.top = 0;
      case KeyAction.scrollEnd:
        open.top = content;
      default:
        return const [];
    }
    open.top = detailTopFor(content, room, open.top);
    return const [];
  }

  /// Keys in the Alt+U list: Enter restores the selected steer to the
  /// front of the draft, `d` dismisses it, `y` copies its text.
  /// Keys in a `/model` or `/effort` picker.
  List<Effect> _pickerAction(PickerOverlay open, RoutedAction action) {
    switch (action.action) {
      case KeyAction.selectPrevious:
        if (open.index > 0) open.index--;
      case KeyAction.selectNext:
        if (open.index < open.options.length - 1) open.index++;
      case KeyAction.choose:
        _closeOverlay();
        if (open.options.isEmpty) return const [];
        final choice = open.options[open.index];
        return open.name == 'model'
            ? select(model: choice)
            : select(effort: choice);
      default:
        break;
    }
    return const [];
  }

  void _undeliveredAction(UndeliveredOverlay open, RoutedAction action) {
    if (_undelivered.isEmpty) {
      _closeOverlay();
      return;
    }
    open.selected = open.selected.clamp(0, _undelivered.length - 1);
    final entry = _undelivered[open.selected];
    switch (action.action) {
      case KeyAction.selectPrevious:
        if (open.selected > 0) open.selected--;
      case KeyAction.selectNext:
        if (open.selected < _undelivered.length - 1) open.selected++;
      case KeyAction.choose:
        _restore(entry);
      case KeyAction.insertText when action.text == 'd':
        _actOn([entry.id]);
        notice = null;
      case KeyAction.insertText when action.text == 'y':
        copier.request(TextCopy(entry.text));
      default:
        return;
    }
    if (_undelivered.isEmpty) _closeOverlay();
  }

  /// Moves undelivered [entry]'s text to the front of the draft and
  /// dismisses it, unless that would take the draft past the budget.
  void _restore(Undelivered entry) {
    final front = _Returned(++_order, entry.text).front(alone: draft.isEmpty);
    final separator = draft.isEmpty ? (_otherParts ? 2 : 0) : 2;
    if (budgetUsed + utf8Length(front) + separator > draftBudgetBytes) {
      notice = Notices.copyIt;
      return;
    }
    // A restore goes first, whatever was returned before it.
    _returns.clear();
    _returnToDraft(_Returned(_order, entry.text));
    _actOn([entry.id]);
    notice = null;
  }

  /// Lists the snapshot's dropped steers that are not dismissed, not acted
  /// on in this run and not held by this client, oldest first.
  void _listUndelivered() {
    _undelivered.clear();
    final requests = mirror.get('meta/requests');
    if (requests is! Map) return;
    final held = {
      ..._draftIds,
      ..._queueIds,
      for (final p in _pending.values) ...[p.id, ...p.ids],
    };
    final found = <(String, int, Undelivered)>[];
    for (final MapEntry(:key, :value) in requests.entries) {
      if (key is! String || value is! Map) continue;
      final reason = value['reason'];
      final details = value['details'];
      if (value['state'] != 'failed' ||
          reason is! String ||
          !reason.startsWith('dropped: ') ||
          value['dismissed'] == true ||
          details is! Map ||
          details['kind'] != 'steer') {
        continue;
      }
      if (_acted.contains(key) || held.contains(key)) continue;
      final text = details['text'];
      if (text is! String) continue;
      final exchange = details['exchange'];
      final order = details['order'];
      found.add((
        exchange is String ? exchange : '',
        order is int ? order : 0,
        Undelivered(key, text),
      ));
    }
    found.sort((a, b) {
      final byExchange = a.$1.compareTo(b.$1);
      return byExchange != 0 ? byExchange : a.$2.compareTo(b.$2);
    });
    _undelivered.addAll([for (final f in found) f.$3]);
  }

  // Esc, Ctrl+C and interrupt.

  /// Esc closes the innermost open layer, one per press (design D8).
  List<Effect> _esc(InputEvent event) {
    if (overlay != null) {
      _closeOverlay();
      return const [];
    }
    if (searchOpen) {
      _closeSearch();
      return const [];
    }
    if (_answering != null) {
      _closeEditor();
      return const [];
    }
    final prompt = prompts.active;
    if (prompt != null && prompt.kind == 'permission') {
      return _answer(prompt, 'deny', event);
    }
    if (_turnRunning) return _interrupt();
    return const [];
  }

  /// Ctrl+C acts on the first layer that applies and never answers a
  /// prompt (design D8).
  List<Effect> _ctrlC() {
    if (overlay != null) {
      _closeOverlay();
      return const [];
    }
    if (searchOpen) {
      _closeSearch();
      return const [];
    }
    if (_answering != null) {
      if (!answer.isEmpty) {
        answer.clear();
        notice = null;
        return const [];
      }
    } else if (_composerOwns && !draft.isEmpty) {
      _clear();
      return const [];
    }
    if (_turnRunning) return _interrupt();
    notice = Notices.ctrlCExits;
    return const [];
  }

  /// Sends `interrupt` unless one is in flight, marking the watched submit
  /// so its queue is never dispatched automatically.
  List<Effect> _interrupt() {
    if (_interruptInFlight || _shuttingDown) return const [];
    _interruptInFlight = true;
    _submit?.interrupted = true;
    return [
      SendCommand({'type': 'interrupt'}),
    ];
  }

  /// Acts on dropped steer [request]: it leaves the Alt+U list for this
  /// run and its `dismiss` is sent, at once when none is in flight.
  List<Effect> dismiss(String request) {
    _actOn([request]);
    return _pumpDismissals();
  }

  /// Records the dismissal intent for [ids] (design D12): each leaves the
  /// list and count at once and waits its turn to be sent.
  void _actOn(Iterable<String> ids) {
    for (final id in [...ids]) {
      if (_acted.add(id)) _dismissWaiting.add(id);
    }
    _undelivered.removeWhere((u) => _acted.contains(u.id));
  }

  /// Sends the next waiting `dismiss` when none is in flight; once command
  /// input has closed the waiting ones are dropped unsent.
  List<Effect> _pumpDismissals() {
    if (_inputClosed) {
      _dismissWaiting.clear();
      return const [];
    }
    if (_dismissals.isNotEmpty || _dismissWaiting.isEmpty) return const [];
    final request = _dismissWaiting.removeAt(0);
    final id = _commandId();
    _dismissals[id] = request;
    return [
      SendCommand({'type': 'dismiss', 'id': id, 'request': request}),
    ];
  }

  /// The engine's command input has closed, or the connection is lost:
  /// nothing more is sent, and waiting dismissals are dropped unsent.
  void commandInputClosed() {
    _inputClosed = true;
    _dismissWaiting.clear();
  }

  /// The ids of steers whose `dismiss` waits to be sent.
  List<String> get dismissalsWaiting => List.unmodifiable(_dismissWaiting);

  /// The undelivered steers the Alt+U list shows, oldest first.
  List<Undelivered> get undelivered => List.unmodifiable(_undelivered);

  /// The returned steers the draft carries.
  Set<String> get draftIds => Set.unmodifiable(_draftIds);

  // Shutdown.

  /// Shutdown has started: nothing more is sent, and the queue and a typed
  /// answer stay for the exit printout.
  void beginShutdown() {
    if (_shuttingDown) return;
    _shuttingDown = true;
    if (_answering != null && !answer.isEmpty) _unsentAnswer = answer.text;
  }

  /// The exit printout's unsent parts, in order, each with its heading.
  List<(String, String)> get unsent => [
    if (_unsentAnswer case final text?) ('answer, not sent', text),
    if (_queue.isNotEmpty) ('queued, not sent', _queue.join('\n\n')),
    if (!draft.isEmpty) ('draft, not sent', draft.text),
  ];

  // The answer editor.

  void _openEditor(OpenPrompt prompt) {
    _answering = prompt.key;
    answer.clear();
    notice = null;
  }

  /// Closes the answer editor; the set-aside draft is back as it was.
  void _closeEditor() {
    _answering = null;
    answer.clear();
  }

  /// Keys while the answer editor is open: they edit the answer buffer, and
  /// Enter sends it.
  List<Effect> _answerAction(RoutedAction action, InputEvent event) {
    switch (action.action) {
      case KeyAction.insertText:
        _answerEdit(action.text ?? '');
      case KeyAction.newline:
        _answerEdit('\n');
      case KeyAction.paste:
        _answerEdit(action.text ?? '');
      case KeyAction.pasteTooLarge:
        notice = Notices.answerLimit;
      case KeyAction.deleteBackward:
        answer.deleteBackward();
      case KeyAction.deleteForward:
        answer.deleteForward();
      case KeyAction.deleteWordBackward:
        answer.deleteWordBackward();
      case KeyAction.wordLeft:
        answer.wordLeft();
      case KeyAction.wordRight:
        answer.wordRight();
      case KeyAction.cursorLeft:
        answer.moveLeft();
      case KeyAction.cursorRight:
        answer.moveRight();
      case KeyAction.lineStart:
        answer.lineStart();
      case KeyAction.lineEnd:
        answer.lineEnd();
      case KeyAction.historyUp:
        if (!answer.rowUp()) answer.home();
      case KeyAction.historyDown:
        if (!answer.rowDown()) answer.lineEnd();
      case KeyAction.submit:
        final prompt = prompts.active;
        if (prompt == null || prompt.key != _answering) return const [];
        return _answer(prompt, answer.text, event, typed: true);
      case KeyAction.pageUp ||
          KeyAction.pageDown ||
          KeyAction.lineUp ||
          KeyAction.lineDown ||
          KeyAction.wheelUp ||
          KeyAction.wheelDown ||
          KeyAction.scrollTop ||
          KeyAction.scrollEnd:
        return dispatch(action);
      default:
        break;
    }
    return const [];
  }

  /// Inserts [s] into the answer: free within its own allowance, and only
  /// the bytes beyond it against the shared budget.
  void _answerEdit(String s) {
    if (s.isEmpty) return;
    final before = math.max(0, answer.bytes - answerAllowanceBytes);
    final after = math.max(
      0,
      answer.bytes + utf8Length(s) - answerAllowanceBytes,
    );
    if (after > before && !_room(after - before, Notices.answerLimit)) return;
    notice = null;
    answer.insert(s);
  }

  // Prompts.

  List<Effect> _promptAction(RoutedAction action, InputEvent event) {
    final prompt = prompts.active!;
    final rows = _rowsOf(prompt);
    switch (action.action) {
      case KeyAction.selectPrevious || KeyAction.selectNext:
        final right = action.action == KeyAction.selectNext;
        if (event is KeyEvent &&
            (event.key == Key.left || event.key == Key.right) &&
            _changePrefix(prompt, right ? 1 : -1)) {
          return const [];
        }
        if (!right && _selected > 0) _selected--;
        if (right && _selected < rows.length - 1) _selected++;
      case KeyAction.detailOrFold:
        overlay = DetailOverlay(prompt.key);
        _firstDrawn = null;
      case KeyAction.choose:
        if (_selected < rows.length) {
          return _choose(prompt, _selected, event, enter: true);
        }
      case KeyAction.chooseNumber:
        final index = (action.number ?? 0) - 1;
        if (index >= 0 && index < rows.length) {
          _selected = index;
          return _choose(prompt, index, event, enter: false);
        }
      case KeyAction.pageUp ||
          KeyAction.pageDown ||
          KeyAction.lineUp ||
          KeyAction.lineDown ||
          KeyAction.wheelUp ||
          KeyAction.wheelDown ||
          KeyAction.scrollTop ||
          KeyAction.scrollEnd:
        return dispatch(action);
      default:
        break;
    }
    return const [];
  }

  /// Right lengthens a selected command grant's prefix by one word, up to
  /// the whole argv; Left shortens it, never below the proposal. Returns
  /// false when the key does not apply.
  bool _changePrefix(OpenPrompt prompt, int by) {
    final grant = _commandGrant(prompt);
    final prefix = _prefix;
    if (grant == null || prefix == null || _selected != _sessionIndex(prompt)) {
      return false;
    }
    final next = prefix + by;
    if (next > grant.argv.length) return true;
    if (next < grant.proposed) return false;
    _prefix = next;
    return true;
  }

  /// Choosing row [index]: `type an answer` opens the answer editor, any
  /// other row answers.
  List<Effect> _choose(
    OpenPrompt prompt,
    int index,
    InputEvent event, {
    required bool enter,
  }) {
    final choices = _choicesOf(prompt);
    if (index >= choices.length) {
      _openEditor(prompt);
      return const [];
    }
    return _answer(prompt, choices[index], event, choice: index, enter: enter);
  }

  /// The frame a key counts against, or null when it counts for no frame:
  /// the last frame written before its acquisition time, at or after the
  /// prompt's first frame in this epoch, with the key at least
  /// [armingDelay] after that first frame (design D8).
  _FrameMark? _keyMark(InputEvent event) {
    if (event is! KeyEvent || event.afterStall) return null;
    final first = _firstDrawn;
    if (first == null) return null;
    final time = event.time;
    _FrameMark? mark;
    for (final m in _frames.toList().reversed) {
      if (m.at <= time) {
        mark = m;
        break;
      }
    }
    if (mark == null || mark.seq < first.seq) return null;
    if (time - first.at < armingDelay) return null;
    return mark;
  }

  /// Whether the active prompt's whole target has been drawn: in the dock,
  /// or across written detail-view frames for its revision and the width.
  bool get _targetSeen {
    if (_targetFits) return true;
    final prompt = prompts.active;
    return prompt != null &&
        _seenOf ==
            (
              key: prompt.key,
              revision: _revisionOf(prompt),
              columns: columns,
            ) &&
        _seenTotal > 0 &&
        _seenRows.length >= _seenTotal;
  }

  /// Sends [text] as the answer to [prompt] when the slot is free and the
  /// key counts; an allow choice also needs the whole target drawn and the
  /// choice and scope drawn as they would be sent.
  List<Effect> _answer(
    OpenPrompt prompt,
    String text,
    InputEvent event, {
    int? choice,
    bool enter = false,
    bool typed = false,
  }) {
    if (_shuttingDown) return const [];
    if (_answerSlot != null) {
      notice = Notices.waitingForAnswer;
      return const [];
    }
    final mark = _keyMark(event);
    if (mark == null) return const [];
    int? prefix;
    if (!typed && text.startsWith('allow')) {
      if (!_targetSeen) return const [];
      final session = text == 'allow-session';
      if (choice != null && (enter || session)) {
        if (mark.promptKey != prompt.key || mark.selected != choice) {
          return const [];
        }
      }
      if (session) {
        if (mark.scopeTooLong) {
          notice = Notices.scopeTooLong;
          return const [];
        }
        final scope = _scopeOf(prompt);
        if (scope != null && mark.scope != scope.key) return const [];
        if (scope is CommandScope) prefix = scope.prefix;
      }
    }
    final line = {
      'type': 'answer',
      'key': prompt.key,
      'text': text,
      'prefix': ?prefix,
    };
    if (typed && !_fits(line)) {
      notice = Notices.answerTooLarge;
      return const [];
    }
    _answerSlot = prompt.key;
    notice = null;
    if (typed) _closeEditor();
    return [SendCommand(line)];
  }

  void _promptChanged() {
    _selected = 0;
    _firstDrawn = null;
    _targetFits = true;
    _seenOf = null;
    _seenRows.clear();
    _seenTotal = 0;
    if (overlay is DetailOverlay) overlay = null;
    if (_answering != null && !_shuttingDown) _closeEditor();
    final prompt = prompts.active;
    _prefix = prompt == null ? null : _commandGrant(prompt)?.proposed;
    // A question that only takes typed text opens its editor at once.
    if (prompt != null &&
        !_shuttingDown &&
        _choicesOf(prompt).isEmpty &&
        prompt.allowText == true) {
      _openEditor(prompt);
    }
  }

  static List<String> _choicesOf(OpenPrompt prompt) {
    final listed = prompt.choices;
    if (listed != null) return listed;
    final choices = prompt.input['choices'];
    if (choices is List<Object?>) return [for (final c in choices) '$c'];
    return prompt.kind == 'permission' ? const ['allow', 'deny'] : const [];
  }

  /// The prompt's rows: its choices, then `type an answer` when it takes
  /// typed text.
  static List<String> _rowsOf(OpenPrompt prompt) => [
    ..._choicesOf(prompt),
    if (prompt.kind != 'permission' && prompt.allowText == true) typeAnAnswer,
  ];

  static int? _sessionIndex(OpenPrompt prompt) {
    final index = _choicesOf(prompt).indexOf('allow-session');
    return index < 0 ? null : index;
  }

  static ({List<String> argv, int proposed, String program, String directory})?
  _commandGrant(OpenPrompt prompt) {
    final grant = prompt.grant;
    if (grant == null || grant['kind'] != 'prefix') return null;
    final argv = grant['argv'];
    final proposed = grant['proposed'];
    final program = grant['program'];
    final directory = grant['directory'];
    if (argv is! List || argv.isEmpty) return null;
    final words = argv is List<String> ? argv : [for (final w in argv) '$w'];
    return (
      argv: words,
      proposed: proposed is int ? proposed.clamp(1, words.length) : 1,
      program: program is String ? program : '',
      directory: directory is String ? directory : '',
    );
  }

  /// The grant an `allow-session` answer would make now, or null.
  SessionScope? _scopeOf(OpenPrompt prompt) {
    final command = _commandGrant(prompt);
    if (command != null) {
      return CommandScope(
        _prefix ?? command.proposed,
        command.argv.length,
        command.argv,
      );
    }
    final grant = prompt.grant;
    if (grant != null && grant['kind'] == 'path') {
      final tool = grant['tool'];
      final path = grant['path'];
      if (tool is String && path is String) return PathScope(tool, path);
    }
    return null;
  }

  static int _revisionOf(OpenPrompt prompt) {
    final revision = prompt.input['revision'];
    return revision is int ? revision : 0;
  }

  /// The active prompt as the dock shows it, or null.
  DockPrompt? get dockPrompt {
    final prompt = prompts.active;
    if (prompt == null) return null;
    final choices = _choicesOf(prompt);
    if (prompt.kind != 'permission') {
      final question = prompt.input['question'];
      return DockPrompt(
        key: prompt.key,
        title: 'question from ${prompt.tool}',
        target: question is String ? question : '',
        targetKind: SafeKind.multiLine,
        choices: _rowsOf(prompt),
        selected: _selected,
        revision: _revisionOf(prompt),
      );
    }
    final input = prompt.input;
    final resolved = input['target'];
    final cwd = input['cwd'];
    final outside = input['outside'] == true;
    final command = _commandGrant(prompt);
    final String target;
    if (resolved is String && resolved.isNotEmpty) {
      target = outside ? '$resolved (outside the workspace)' : resolved;
    } else {
      final argument = argumentText(input) ?? '';
      target = command == null && cwd is String && cwd.isNotEmpty
          ? '$argument  in $cwd'
          : argument;
    }
    final session = _sessionIndex(prompt);
    return DockPrompt(
      key: prompt.key,
      title: 'permission: ${prompt.tool}',
      titleSuffix: prompt.grant?['table'] == 'full' ? ' · table full' : null,
      target: target,
      targetExtra: command == null
          ? const []
          : ['program ${command.program}', 'in ${command.directory}'],
      preview: [for (final line in promptBody(prompt.tool, input)) line.raw],
      choices: [
        for (final c in choices)
          switch (c) {
            'allow' when session != null => 'once',
            'allow-session' => 'session',
            _ => c,
          },
      ],
      selected: _selected,
      revision: _revisionOf(prompt),
      sessionChoice: session,
      scope: _scopeOf(prompt),
    );
  }

  /// The working row's text while a turn runs, else null.
  String? get workingText {
    final since = _runningSince;
    if (since == null) return null;
    return 'working ${(_clock() - since).inSeconds}s · Esc to stop';
  }

  /// The status line's text at the window's width.
  String get statusText {
    final running = _runningSince != null;
    return statusLine(
      width: columns,
      model: modelName,
      effort: effort,
      modelNextTurn: running && _turnModel != modelName,
      effortNextTurn: running && _turnEffort != effort,
      models: models,
      context: contextSegment(compaction),
      notices: [
        if (compactionStopped(compaction)) 'compaction: stopped (/context)',
        if (_undelivered.isNotEmpty)
          '${_undelivered.length} undelivered steers (Alt+U)',
      ],
      workspace: workspace,
      jobs: _runningJobs(),
      session: session,
    );
  }

  /// The jobs the tree holds that have not ended, or null without a tree.
  int? _runningJobs() {
    if (!mirror.isValid) return null;
    final jobs = mirror.get('jobs');
    if (jobs is! Map) return 0;
    return jobs.values
        .where(
          (job) =>
              job is Map &&
              !const {'settled', 'failed', 'cancelled'}.contains(job['state']),
        )
        .length;
  }

  /// The lines an overlay draws in place of the transcript, or null.
  List<String>? get overlayLines => switch (overlay) {
    HelpOverlay(:final lines) => lines,
    CommandOverlay(:final lines) => lines,
    PickerOverlay(:final name, :final options, :final index) => [
      'pick the $name (Enter picks, Esc closes)',
      for (var i = 0; i < options.length; i++)
        '${i == index ? '>' : ' '} ${options[i]}',
    ],
    _ => null,
  };

  /// What the screen draws now: [transcript] rows when given, else one
  /// frame of the transcript. A frame scans a slice of the search, wraps
  /// the visible rows within its budget, then a slice of the rest.
  ScreenInput screenInput({List<List<SafeRun>>? transcript}) {
    if (transcript != null) return _input(transcript);
    if (overlayLines case final lines?) {
      return _input([
        for (final line in lines.take(math.max(0, this.rows - 2)))
          ...wrapRow(safeRow(line), columns).take(1),
      ]);
    }
    this.transcript.beginFrame();
    copier.frame();
    if (searchOpen) {
      search.step();
      if (search.takeReveal() case final match?) {
        this.transcript.reveal(match.block, match.offset);
      }
    }
    final window = _window();
    final rows = [
      for (final row in window.rows) row.runs,
      if (window.marker case final marker?) safeRow(marker),
      if (searchOpen) _searchBar(),
    ];
    final input = _input(rows);
    this.transcript
      ..background()
      ..endFrame();
    return input;
  }

  /// Whether another frame has work: wrapping or a search scan.
  bool get needsFrame =>
      transcript.rewrapping ||
      (searchOpen && search.working) ||
      copier.needsFrame;

  /// The search bar: the query, the match count and what is not searched.
  List<SafeRun> _searchBar() {
    final status = search.status;
    final runs = [
      const SafeRun('/ '),
      ...safeRow(search.query),
      if (status.isNotEmpty) SafeRun('  $status'),
      const SafeRun(' · $cardOutputNotSearchedText'),
    ];
    return wrapRow(runs, math.max(1, columns)).first;
  }

  /// Input while the search bar is open: typing edits the query, Enter
  /// and Shift+Enter move between matches, Esc closes it and restores the
  /// scroll position. The draft does not change.
  List<Effect> _searchAction(RoutedAction action) {
    switch (action.action) {
      case KeyAction.insertText || KeyAction.paste:
        final query = search.query + (action.text ?? '');
        if (utf8Length(query) > queryLimitBytes) {
          notice = queryTooLongText;
        } else {
          notice = null;
          search.setQuery(query);
        }
      case KeyAction.deleteBackward:
        final query = search.query;
        if (query.isNotEmpty) {
          final runes = query.runes.toList()..removeLast();
          search.setQuery(String.fromCharCodes(runes));
        }
      case KeyAction.submit:
        search.next();
      case KeyAction.newline:
        search.previous();
      case KeyAction.escape || KeyAction.cancel:
        _closeSearch();
      case KeyAction.pageUp ||
          KeyAction.pageDown ||
          KeyAction.lineUp ||
          KeyAction.lineDown ||
          KeyAction.wheelUp ||
          KeyAction.wheelDown ||
          KeyAction.scrollTop ||
          KeyAction.scrollEnd:
        return dispatch(action);
      default:
        break;
    }
    return const [];
  }

  void _openSearch() {
    searchOpen = true;
    _searchMark = transcript.saveScroll();
    search.setQuery('');
  }

  void _closeSearch() {
    searchOpen = false;
    search.setQuery('');
    if (_searchMark case final mark?) transcript.restoreScroll(mark);
    _searchMark = null;
  }

  ScreenInput _input(List<List<SafeRun>> transcript) => ScreenInput(
    columns: columns,
    rows: rows,
    status: statusText,
    working: workingText,
    queue: queueRows,
    draft: _answering != null ? answer.drawn : draft.drawn,
    cursor: _answering != null ? answer.drawnCursor : draft.drawnCursor,
    prompt: dockPrompt,
    detail: overlay is DetailOverlay,
    detailTop: switch (overlay) {
      final DetailOverlay open => open.top,
      _ => 0,
    },
    transcript: transcript,
    notice: notice ?? _selectionNotice,
    draftRevision: _answering != null ? null : draft.revision,
  );

  /// Applies one named action and returns the effects.
  List<Effect> dispatch(RoutedAction action) {
    switch (action.action) {
      case KeyAction.quit:
        // Ctrl+D quits on an empty draft.
        if (!draft.isEmpty) return const [];
        beginShutdown();
        return const [ExitClient()];
      case KeyAction.insertText when action.text == '\t' && _complete():
        break;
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
      case KeyAction.pullQueued:
        _pullQueued();
      case KeyAction.undeliveredSteers:
        if (_undelivered.isNotEmpty) overlay = UndeliveredOverlay();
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
        _closeOverlay();
      case KeyAction.detailOrFold:
        transcript.toggleFold();
      case KeyAction.search:
        _openSearch();
      case KeyAction.pageUp:
        transcript.scrollBy(_page);
      case KeyAction.pageDown:
        transcript.scrollBy(-_page);
      case KeyAction.lineUp:
        transcript.scrollBy(1);
      case KeyAction.lineDown:
        transcript.scrollBy(-1);
      case KeyAction.wheelUp:
        transcript.scrollBy(wheelRows);
      case KeyAction.wheelDown:
        transcript.scrollBy(-wheelRows);
      case KeyAction.scrollTop:
        transcript.scrollToTop();
      case KeyAction.scrollEnd:
        transcript.follow();
      default:
        break;
    }
    return const [];
  }

  /// The rows a PgUp or PgDn moves: the window less one row of overlap.
  int get _page => math.max(1, _transcriptHeight() - 2);

  void _changeDraft(bool Function() change) {
    if (change()) notice = null;
  }

  /// Inserts [s] at the cursor, refusing it whole past the budget.
  void _edit(String s, String refusal, {bool chip = false}) {
    if (s.isEmpty) return;
    if (!_room(utf8Length(s) + _queueDraftSeparator(), refusal)) return;
    draft.insert(s, chip: chip);
  }

  int _queueDraftSeparator() => _otherParts && draft.isEmpty ? 2 : 0;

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
        beginShutdown();
        return const [ExitClient()];
      case 'help':
        overlay = HelpOverlay(helpLines);
      case 'model':
        if (_turnRunning) {
          notice = Notices.modelAfterTurn;
          return const [];
        }
        overlay = PickerOverlay(
          'model',
          models,
          math.max(0, models.indexOf(modelName ?? '')),
        );
      case 'effort':
        overlay = PickerOverlay(
          'effort',
          efforts,
          math.max(0, efforts.indexOf(effort ?? '')),
        );
      case 'sense':
        final steps = mirror.isValid ? mirror.get('body/steps') : null;
        overlay = CommandOverlay(
          name,
          senseLines(steps is Map ? steps : const {}, currentCap: sensoriumCap),
        );
      case 'context':
        overlay = CommandOverlay(name, contextLines(compaction));
      default:
        overlay = CommandOverlay(name);
    }
    return const [];
  }

  /// Tab on a draft that is a prefix of one client command completes it.
  bool _complete() {
    final text = draft.text;
    final match = RegExp(r'^/([a-z]*)$').firstMatch(text);
    if (match == null) return false;
    final names = [
      for (final name in clientCommands)
        if (name.startsWith(match[1]!)) name,
    ];
    if (names.length != 1 || names.single == match[1]) return false;
    _edit(names.single.substring(match[1]!.length), Notices.draftLimit);
    return true;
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
    if (_refuseShadowed() || _refuseConcealed(steer: false)) return const [];
    final text = draft.text;
    final command = _clientCommand(text);
    if (command != null) return _runClientCommand(command);
    if (text.trim().isEmpty) return const [];
    if (_submit != null || _dispatchPending) return _queueDraft();
    if (_selectionOutstanding) {
      // Sent once the selection's outcome is drawn, if the draft is
      // unchanged then (design D11).
      _waitingEnter = draft.revision;
      return const [];
    }
    final sent = _sendSubmit(text, ids: _draftIds);
    if (sent == null) {
      notice = _withChipHint(Notices.promptTooLarge);
      return const [];
    }
    _draftIds.clear();
    _consumeDraft();
    return [sent];
  }

  /// Empties the draft after its text went into a send or the queue.
  void _consumeDraft() {
    draft.clear();
    _returns.clear();
    notice = null;
  }

  /// Adds the draft to the queue; a command entry is never joined with
  /// other text, and its restoring slash must fit the budget.
  List<Effect> _queueDraft() {
    final text = draft.text;
    final command = isCommandEntry(text);
    if (_queue.isNotEmpty && (command || isCommandEntry(_queue.first))) {
      notice = Notices.sentAlone;
      return const [];
    }
    if (command && !_room(1, Notices.draftLimit)) return const [];
    if (_queue.isEmpty) _queueOrder = ++_order;
    _queue.add(text);
    _queueBytes += draft.bytes;
    _queueIds.addAll(_draftIds);
    _draftIds.clear();
    _consumeDraft();
    return const [];
  }

  List<Effect> _altM() {
    if (_refuseShadowed() || _refuseConcealed(steer: true)) return const [];
    final command = _clientCommand(draft.text);
    if (command != null) return _runClientCommand(command);
    final submit = _submit;
    if (submit == null && !_dispatchPending) return _enter();
    if (submit == null) {
      // The queue waits on a selection: the draft joins it, as with Enter.
      return draft.text.trim().isEmpty ? const [] : _queueDraft();
    }
    // Command isolation first.
    final draftEmpty = draft.text.trim().isEmpty;
    final queuedCommand = _queue.isNotEmpty && isCommandEntry(_queue.first);
    if (isCommandEntry(draft.text) || (queuedCommand && draftEmpty)) {
      notice = Notices.cannotSteer;
      return const [];
    }
    if (queuedCommand) {
      notice = Notices.sentAlone;
      return const [];
    }
    final exchange = submit.exchange;
    if (!submit.admitted || exchange == null || !_running(exchange, submit)) {
      notice = Notices.steeringOpens;
      return const [];
    }
    final parts = [..._queue, if (!draftEmpty) draft.text];
    if (parts.isEmpty) return const [];
    if (_pending.values.where((p) => p.steer).length >= maxPendingSteers) {
      notice = Notices.tooManySteers;
      return const [];
    }
    final id = _nextId();
    // Every entry of a steer loses the escape of a leading `//`.
    final payload = [for (final part in parts) _literalOf(part)].join('\n\n');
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
    _pending[id] = PendingSend._(
      id,
      payload,
      steer: true,
      order: ++_order,
      ids: [..._queueIds, ..._draftIds],
    );
    _queue.clear();
    _queueBytes = 0;
    _queueIds.clear();
    _draftIds.clear();
    _consumeDraft();
    return [SendCommand(line)];
  }

  /// Alt+Up: the last queued entry goes back to the front of the draft; a
  /// command entry is kept alone.
  void _pullQueued() {
    if (_queue.isEmpty) return;
    final last = _queue.last;
    if (!draft.isEmpty &&
        (isCommandEntry(last) || isCommandEntry(draft.text))) {
      notice = Notices.keptAlone;
      return;
    }
    _queue.removeLast();
    _queueBytes -= utf8Length(last);
    if (_queue.isEmpty) {
      _draftIds.addAll(_queueIds);
      _queueIds.clear();
      _dispatchPending = false;
    }
    // Behind the entry, the draft's leading `//` loses its escape.
    if (draft.text.startsWith('//')) draft.spliceFront(1, '');
    draft.prepend(last);
    notice = null;
  }

  /// A command at the draft's start whose `/` or name comes from a
  /// collapsed paste: its token as typed, its name, where the token ends,
  /// whether its notice is too wide to confirm, and whether it is literal
  /// text (`//`).
  ({String token, String name, int end, bool long, bool literal})?
  get _concealed {
    if (!draft.hasChip) return null;
    final match = RegExp(r'^/(\S+)').firstMatch(draft.text);
    if (match == null) return null;
    final end = match.end;
    if (!draft.chips.any((c) => c.start < end)) return null;
    final name = match[1]!;
    final literal = name.startsWith('/');
    final long =
        !literal &&
        runColumns(safeRow(Notices.pasteStarts(name))) > concealedNoticeColumns;
    return (
      token: match[0]!,
      name: name,
      end: end,
      long: long,
      literal: literal,
    );
  }

  /// Marks the chip a concealed command starts in.
  void _noteChips() {
    for (final chip in draft.chips) {
      chip.note = null;
    }
    final concealed = _concealed;
    if (concealed == null) return;
    final chip = draft.chips.firstWhere((c) => c.start < concealed.end);
    chip.note = concealed.long
        ? 'starts with a long command'
        : 'starts ${concealed.token}';
  }

  /// Refuses a concealed command: Alt+M always, Enter until it was
  /// acquired after a written frame drew the notice for this draft
  /// revision. Literal text is no command.
  bool _refuseConcealed({required bool steer}) {
    final concealed = _concealed;
    if (concealed == null || concealed.literal) return false;
    if (concealed.long) {
      notice = Notices.longCommand;
      return true;
    }
    final text = Notices.pasteStarts(concealed.name);
    if (!steer && _drawnBefore(text)) return false;
    notice = text;
    return true;
  }

  /// Whether a frame written before the current key's acquisition drew
  /// [text] as the notice for this draft revision.
  bool _drawnBefore(String text) {
    final event = _event;
    if (event is! KeyEvent || event.afterStall) return false;
    return _frames.any(
      (m) =>
          m.notice == text &&
          m.draftRevision == draft.revision &&
          m.at <= event.time,
    );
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
  SendCommand? _sendSubmit(String text, {Iterable<String> ids = const []}) {
    final id = _nextId();
    final line = {
      'type': 'submit',
      'id': id,
      'text': text,
      'turn': mirror.turn,
    };
    if (!_fits(line)) return null;
    final send = PendingSend._(
      id,
      text,
      steer: false,
      order: ++_order,
      ids: ids,
    );
    _pending[id] = send;
    _submit = send;
    return SendCommand(line);
  }

  /// Asks the engine for [model] or [effort]; the queue then waits for the
  /// reply to be drawn before an automatic dispatch (design D11).
  List<Effect> select({String? model, String? effort}) {
    if (_selectionOutstanding) {
      notice = Notices.selectionPending;
      return const [];
    }
    _selectionOutstanding = true;
    _selectionReplied = false;
    return [
      SendCommand({'type': 'select', 'model': ?model, 'effort': ?effort}),
    ];
  }

  /// A frame finished writing at [at] (now when not given): an accepted
  /// selection is now drawn, and [frame], when given, is what the terminal
  /// shows; the arming log records it.
  List<Effect> frameWritten([ScreenFrame? frame, Duration? at]) {
    final mark = _FrameMark(
      ++_frameSeq,
      at ?? _clock(),
      promptKey: frame?.promptKey,
      selected: frame == null || frame.detail ? null : frame.promptSelected,
      scope: frame?.promptScope,
      scopeTooLong: frame?.scopeTooLong ?? false,
      notice: frame?.notice,
      draftRevision: frame?.draftRevision,
    );
    _frames.addLast(mark);
    while (_frames.length > frameLogSize) {
      _frames.removeFirst();
    }
    if (frame != null) _drew(frame, mark);
    return _selectionDrawn();
  }

  /// A frame drew the outstanding selection's outcome: the queue marked
  /// `dispatch pending` goes, or else a waiting Enter whose draft did not
  /// change since.
  List<Effect> _selectionDrawn() {
    if (!_selectionOutstanding || !_selectionReplied) return const [];
    _selectionOutstanding = false;
    _selectionReplied = false;
    notice ??= _selectionNotice;
    _selectionNotice = null;
    final waiting = _waitingEnter;
    _waitingEnter = null;
    final dispatch = _dispatchPending;
    _dispatchPending = false;
    // Once shutdown starts nothing more is sent.
    if (_shuttingDown) return const [];
    if (dispatch) return _dispatchQueue();
    if (waiting != null && waiting == draft.revision) return _enter();
    return const [];
  }

  /// The frame log entry of the frames the terminal holds.
  int get frameLogLength => _frames.length;

  void _drew(ScreenFrame frame, _FrameMark mark) {
    final prompt = prompts.active;
    if (prompt == null || frame.promptKey != prompt.key) return;
    final revision = _revisionOf(prompt);
    if (frame.detail) {
      if (frame.promptRevision != revision || frame.columns != columns) return;
      final id = (key: prompt.key, revision: revision, columns: columns);
      if (_seenOf != id || _seenTotal != frame.targetRows) {
        _seenOf = id;
        _seenRows.clear();
        _seenTotal = frame.targetRows;
      }
      for (var row = frame.detailFrom; row < frame.detailTo; row++) {
        _seenRows.add(row);
      }
      return;
    }
    if (overlay != null) return;
    _targetFits = frame.targetFits;
    _firstDrawn ??= (seq: mark.seq, at: mark.at);
  }

  // Engine events.

  /// Applies one engine event and returns the effects.
  List<Effect> applyEvent(Map<String, Object?> event) => [
    ..._applyEvent(event),
    ..._afterInput(),
    ..._viewEffects(),
  ];

  /// Bookkeeping after every input or engine event: an emptied draft
  /// dismisses the returned steers it carried, the chips note a concealed
  /// command, and a waiting dismissal goes out when none is in flight.
  List<Effect> _afterInput() {
    if (draft.isEmpty && _draftIds.isNotEmpty) {
      _actOn(_draftIds);
      _draftIds.clear();
    }
    _noteChips();
    return _pumpDismissals();
  }

  /// Scrolls the transcript [rows] up (positive) or down (negative).
  List<Effect> scrollBy(int rows) {
    transcript.scrollBy(rows);
    return _viewEffects();
  }

  /// Scrolls the transcript to its first row.
  List<Effect> scrollToTop() {
    transcript.scrollToTop();
    return _viewEffects();
  }

  /// A read's backoff ended: the loader may read again.
  List<Effect> tick() {
    loader.wake();
    copier.tick();
    return _viewEffects();
  }

  /// How long until [tick] has work: a read's backoff or a copy's
  /// deadline; null when neither waits.
  Duration? get readDelay {
    final deadlines = [?loader.nextDeadline, ?copier.nextWake];
    if (deadlines.isEmpty) return null;
    final delay = deadlines.reduce((a, b) => a < b ? a : b) - _clock();
    return delay.isNegative ? Duration.zero : delay;
  }

  /// Sends the transcript window to the loader and returns its reads.
  List<Effect> _viewEffects() {
    loader.setView(_window().loaderView);
    return [for (final command in loader.takeCommands()) SendCommand(command)];
  }

  /// A left-button drag over the transcript selects its text; releasing
  /// the button copies it.
  void _mouse(MouseEvent event) {
    final cell = _cellAt(event.column, event.row);
    switch (event.action) {
      case MouseAction.press:
        if (event.button != 0) return;
        _dragFrom = cell;
        _dragTo = cell;
      case MouseAction.move:
        if (_dragFrom == null || event.button != 0 || cell == null) return;
        _dragTo = cell;
      case MouseAction.release:
        final from = _dragFrom;
        final to = _dragTo;
        _dragFrom = null;
        _dragTo = null;
        if (from == null || to == null || from == to) return;
        final forward =
            from.$1 < to.$1 ||
            (from.$1 == to.$1 &&
                (from.$2 < to.$2 || (from.$2 == to.$2 && from.$3 <= to.$3)));
        final (first, last) = forward ? (from, to) : (to, from);
        final start = _pointAt(first, end: false);
        final end = _pointAt(last, end: true);
        if (start == null || end == null) return;
        copier.request(SelectionCopy(_copySource, start, end));
      case MouseAction.wheelUp || MouseAction.wheelDown:
        return;
    }
  }

  /// The transcript cell under screen [column] and [row] (both from 1):
  /// block index, row index in the block, and column; null outside it.
  (int, int, int)? _cellAt(int column, int row) {
    final window = transcript.lastWindow;
    if (window == null) return null;
    final shown =
        window.rows.length +
        (window.marker == null ? 0 : 1) +
        (searchOpen ? 1 : 0);
    final index = row - 1 - (_transcriptHeight() - shown);
    if (index < 0 || index >= window.positions.length) return null;
    final (block, line) = window.positions[index];
    return (block, line, math.max(0, column - 1));
  }

  /// The selection point at [cell]: the start of the character under it,
  /// or with [end] the offset after it.
  SelectionPoint? _pointAt((int, int, int) cell, {required bool end}) {
    final (b, r, column) = cell;
    final all = transcript.blocks;
    final width = transcript.lastWindow?.width;
    if (b >= all.length || width == null) return null;
    final block = all[b];
    final rows = transcript.rowsOf(block, width);
    if (r >= rows.length) return null;
    final row = rows[r];
    int pick(({int start, int end}) at) => end ? at.end : at.start;
    final card = block.card;
    if (card == null) {
      final text = block.text;
      final offset = row.offset ?? 0;
      final lineStart = offset == 0
          ? 0
          : text.lastIndexOf('\n', offset - 1) + 1;
      var lineEnd = text.indexOf('\n', offset);
      if (lineEnd < 0) lineEnd = text.length;
      final before = columnsOf(text, lineStart, offset, SafeKind.multiLine);
      return SelectionPoint(
        b,
        pick(
          characterAt(
            text,
            lineStart,
            lineEnd,
            SafeKind.multiLine,
            before + column,
          ),
        ),
      );
    }
    int columnsFrom(int first) {
      var columns = column;
      for (var i = first; i < r; i++) {
        columns += runColumns(rows[i].runs);
      }
      return columns;
    }

    final head = cardHead(card);
    final headRows = wrapRow(safeRow(head), width).length;
    if (r < headRows) {
      return SelectionPoint(
        b,
        pick(
          characterAt(
            head,
            0,
            head.length,
            SafeKind.singleLine,
            columnsFrom(0),
          ),
        ),
        part: SelectionPart.head,
      );
    }
    final unit = row.unit;
    if (unit != null) {
      final line = row.line ?? 0;
      var first = r;
      while (first > 0 &&
          rows[first - 1].unit == unit &&
          rows[first - 1].line == line) {
        first--;
      }
      final String? text;
      if (unit.isTail) {
        final tail = _copySource.tailLines(unit.handle);
        text = tail == null ? null : tail[line];
      } else {
        text = _copySource.pageLine(unit.handle, line);
      }
      return SelectionPoint(
        b,
        text == null
            ? 0
            : pick(
                characterAt(
                  text,
                  0,
                  text.length,
                  SafeKind.multiLine,
                  columnsFrom(first),
                ),
              ),
        part: SelectionPart.output,
        line: line,
      );
    }
    var first = r;
    while (first > headRows && rows[first - 1].unit == null) {
      first--;
    }
    final foot = cardFoot(card);
    return SelectionPoint(
      b,
      pick(
        characterAt(
          foot,
          0,
          foot.length,
          SafeKind.singleLine,
          columnsFrom(first),
        ),
      ),
      part: SelectionPart.foot,
    );
  }

  /// The transcript's window at the current size, less the search bar.
  TranscriptWindow _window() => transcript.window(
    math.max(1, columns),
    math.max(1, _transcriptHeight() - (searchOpen ? 1 : 0)),
  );

  int _transcriptHeight() {
    final blank = layoutScreen(_input(const []));
    return blank.rows.where((row) => row.kind == RowKind.transcript).length;
  }

  List<Effect> _applyEvent(Map<String, Object?> event) {
    final to = event['to'];
    if (to is String && loader.owns(to)) {
      if (event['type'] == 'reply') {
        loader.onReply(to, event);
      } else if (event['type'] == 'error') {
        loader.onError(to, '${event['message']}');
      }
      return const [];
    }
    switch (event['type']) {
      case 'hello':
        final model = event['model'];
        final session = event['session'];
        if (model is String) modelName = model;
        if (session is String) this.session = session;
        if (event['effort'] case final String value) effort = value;
        if (event['workspace'] case final String value) workspace = value;
        if (event['models'] case final List<Object?> list) {
          models = list.whereType<String>().toList();
        }
        if (event['efforts'] case final List<Object?> list) {
          efforts = list.whereType<String>().toList();
        }
        if (event['sensorium'] case {'maxTokens': final int cap}) {
          sensoriumCap = cap;
        }
        return const [];
      case 'compaction_status':
        _applyStatus(event, always: false);
        return const [];
      case 'prompt':
        final prompt = OpenPrompt.fromJson(event['item']);
        if (prompt == null) return const [];
        final active = prompts.active;
        if (active != null &&
            active.key == prompt.key &&
            _revisionOf(active) != _revisionOf(prompt)) {
          // A new target revision asks for a new inspection.
          prompts.reviseActive(prompt);
          _targetFits = true;
          _seenOf = null;
          _seenRows.clear();
          _seenTotal = 0;
          return const [];
        }
        if (prompts.offer(prompt)) _promptChanged();
        return const [];
      case 'withdraw':
        final key = event['key'];
        if (key is String && prompts.remove(key)) _promptChanged();
        return const [];
      case 'snapshot':
        final offset = event['offset'];
        final turn = event['turn'];
        final tree = event['tree'];
        if (offset is int && turn is int && tree is Map<String, Object?>) {
          mirror.applySnapshot(offset, turn, tree);
          _applyStatus(event, always: true);
          _listUndelivered();
          if (_gapOpen) {
            _gapOpen = false;
            _gapThrough = turn;
          }
          transcript.invalidate();
        }
      case 'resync':
        mirror.invalidate();
        loader.resync();
        _streams.clear();
        _callStarted.clear();
        _gapOpen = true;
        transcript.invalidate();
        search.resync();
        _generation++;
        return const [];
      case 'stream':
        _onStream(event);
        return const [];
      case 'update':
        _applyUpdate(event);
      case 'reply':
        _onReply(event);
      case 'error':
        _onError(event);
    }
    _trackRunning();
    return _reconcile();
  }

  /// Starts or stops the working row's clock with the newest exchange.
  void _trackRunning() {
    final running = mirror.isValid && _newestExchangeRunning();
    if (!running) {
      _runningSince = null;
    } else if (_runningSince == null) {
      _runningSince = _clock();
      _turnModel = modelName;
      _turnEffort = effort;
    }
  }

  bool _newestExchangeRunning() {
    final exchanges = mirror.get('body/exchanges');
    if (exchanges is! Map || exchanges.isEmpty) return false;
    final newest = (exchanges.keys.whereType<String>().toList()..sort()).last;
    final node = exchanges[newest];
    return node is Map && node['state'] == 'running';
  }

  void _applyUpdate(Map<String, Object?> event) {
    final offset = event['offset'];
    final raw = event['record'];
    if (offset is! int || raw is! Map<String, Object?>) return;
    final turn = raw['turn'];
    final path = raw['path'];
    final op = Op.fromWire('${raw['op']}');
    if (turn is! int || path is! String || op == null) return;
    final applied = mirror.applyUpdate(
      offset,
      JournalRecord(turn: turn, path: path, op: op, value: raw['value']),
    );
    if (!applied) return;
    transcript.invalidate();
    final segments = path.split('/');
    if (segments.length >= 3 && segments[0] == 'body') {
      if (segments[1] == 'calls') _timeCall(segments[2]);
      if (segments[1] == 'exchanges') _timeExchange(segments[2]);
      if (segments[1] == 'steps') _dropCommittedStream(segments[2]);
    }
  }

  /// Notes when this client saw call [key] start and end.
  void _timeCall(String key) {
    final node = mirror.get('body/calls/$key');
    if (node is! Map) return;
    final status = node['status'];
    if (status == 'pending' || status == 'running') {
      _callStarted.putIfAbsent(key, _clock);
      return;
    }
    final started = _callStarted.remove(key);
    if (started != null) _elapsed[key] = _clock() - started;
  }

  /// Notes when this client saw exchange [key] start and end.
  void _timeExchange(String key) {
    final node = mirror.get('body/exchanges/$key');
    if (node is! Map) return;
    if (node['state'] == 'running') {
      _exchangeStarted.putIfAbsent(key, _clock);
      return;
    }
    final started = _exchangeStarted.remove(key);
    if (started != null) _exchangeElapsed[key] = _clock() - started;
  }

  /// Applies the compaction status [event] carries: a `compaction_status`
  /// whose `(selection, offset)` is below the last one applied is dropped
  /// unless [always].
  void _applyStatus(Map<String, Object?> event, {required bool always}) {
    final selection = event['selection'];
    final offset = event['offset'];
    final status = event['compaction'];
    if (selection is! int || offset is! int) return;
    final last = _statusPair;
    if (!always &&
        last != null &&
        (selection < last.$1 || (selection == last.$1 && offset < last.$2))) {
      return;
    }
    _statusPair = (selection, offset);
    if (status is Map<String, Object?>) compaction = status;
  }

  /// A step that committed its output no longer shows its stream.
  void _dropCommittedStream(String key) {
    final node = mirror.get('body/steps/$key');
    if (node is! Map || node['state'] == 'running') return;
    final turn = int.tryParse(key.startsWith('s-') ? key.substring(2) : key);
    if (turn != null) _streams.remove(turn);
  }

  void _onStream(Map<String, Object?> event) {
    final turn = event['turn'];
    final delta = event['delta'];
    if (event['kind'] != 'text' || turn is! int || delta is! String) return;
    if (_gapOpen || turn <= _gapThrough || !mirror.isValid) return;
    final step = mirror.get('body/steps/s-${turn.toString().padLeft(8, '0')}');
    if (step is Map && step['state'] != 'running') return;
    _streams[turn] = '${_streams[turn] ?? ''}$delta';
    transcript.invalidate();
  }

  void _onReply(Map<String, Object?> event) {
    final to = event['to'];
    switch (to) {
      case 'select':
        if (event['model'] case final String value) modelName = value;
        if (event['effort'] case final String value) effort = value;
        _applyStatus(event, always: true);
        if (_selectionOutstanding) _selectionReplied = true;
        return;
      case 'answer':
        // The answer was accepted: its prompt is settled and closes.
        final key = event['key'];
        if (key == _answerSlot) _freeAnswerSlot();
        if (key is String && prompts.remove(key)) _promptChanged();
        return;
      case 'interrupt':
        _interruptInFlight = false;
        return;
    }
    if (_dismissals.remove(to) != null) return;
    final send = _pending[to];
    if (send == null) return;
    if (send.steer && event['state'] == 'failed') {
      // Recorded, but dropped by its own admission.
      _steerDropped(send, '${event['reason']}');
      return;
    }
    if (event['state'] != 'admitted' || send.admitted) return;
    send.admitted = true;
    final exchange = event['exchange'];
    if (exchange is String) send.exchange = exchange;
    // The returned steers it carries are delivered with it.
    _actOn(send.ids);
  }

  /// Frees the answer slot; the wait it caused is over.
  void _freeAnswerSlot() {
    _answerSlot = null;
    if (notice == Notices.waitingForAnswer) notice = null;
  }

  void _onError(Map<String, Object?> event) {
    final to = event['to'];
    final message = event['message'];
    switch (to) {
      case 'answer':
        // Refused: the slot is free, and the prompt, still open, shows why;
        // a withdrawn prompt's refusal shows nothing.
        final key = _answerSlot;
        _freeAnswerSlot();
        if (key != null && prompts.active?.key == key && message is String) {
          notice = message;
        }
        return;
      case 'interrupt':
        _interruptInFlight = false;
        if (message is String) notice = message;
        return;
      case null:
        // An error for no command settles nothing.
        if (message is String) notice = message;
        return;
    }
    if (_dismissals.remove(to) != null) return;
    if (to == 'select') {
      if (!_selectionOutstanding) return;
      // Drawn before anything waiting on it moves; a waiting Enter's text
      // stays in the draft.
      _selectionReplied = true;
      _waitingEnter = null;
      notice = _selectionNotice = message is String
          ? '${Notices.selectionRefused}: $message'
          : Notices.selectionRefused;
      if (_dispatchPending && !_shuttingDown) {
        // Marked before this refusal, so `done` came first: the queue
        // goes back, unsent.
        _dispatchPending = false;
        notice = Notices.queueReturned;
        _returnQueue();
      }
      return;
    }
    final send = _pending.remove(to);
    if (send == null) return;
    if (identical(send, _submit)) {
      _submit = null;
      if (!_shuttingDown) _returnQueue();
    }
    _returnSend(send);
    // The refusal shows, unless a returned command was kept as text.
    if (message is String && (send.steer || notice != Notices.keptAsText)) {
      notice = message;
    }
  }

  /// Settles the pending steers whose request the mirror shows: delivered
  /// once completed or listed by a step, returned once dropped. A steer
  /// absent from the mirror stays pending.
  void _settleSteers() {
    if (!mirror.isValid) return;
    for (final send in [..._pending.values]) {
      if (!send.steer) continue;
      final node = mirror.get('meta/requests/${send.id}');
      if (node is! Map) continue;
      final state = node['state'];
      final reason = node['reason'];
      if (state == 'failed' && reason is String) {
        _steerDropped(send, reason);
      } else if (state == 'completed') {
        _pending.remove(send.id);
        if (!send.admitted) _actOn(send.ids);
      }
    }
  }

  /// Steer [send] was dropped for [reason]: its text goes back to the
  /// draft carrying its own id, with no `dismiss` yet.
  void _steerDropped(PendingSend send, String reason) {
    if (_pending.remove(send.id) == null) return;
    _returnSend(send, own: true);
    final why = reason.startsWith('dropped: ')
        ? reason.substring('dropped: '.length)
        : reason;
    notice = Notices.notDelivered(why);
  }

  /// Puts refused or dropped [send] back at the front of the draft with
  /// the returned steers it carried, and its own id when [own].
  void _returnSend(PendingSend send, {bool own = false}) {
    final text = send.text;
    _returnToDraft(
      send.steer
          ? _Returned(send.order, text)
          : _Returned(
              send.order,
              _literalOf(text),
              command: isCommandEntry(text),
            ),
      [...send.ids, if (own) send.id],
    );
  }

  /// Settles the watched submit once its reply admitted it and the mirror
  /// holds its request's outcome.
  List<Effect> _reconcile() {
    _settleSteers();
    final submit = _submit;
    if (submit == null || !submit.admitted || !mirror.isValid) return const [];
    final request = mirror.get('meta/requests/${submit.id}');
    if (request is! Map) return const [];
    final state = request['state'];
    if (state != 'completed' && state != 'failed') return const [];
    if (!_handled.add(submit.id)) return const [];
    _pending.remove(submit.id);
    _submit = null;
    // Admitted and settled: the steers it carried are delivered.
    _actOn(submit.ids);
    final outcome = request['outcome'];
    final done =
        state == 'completed' && outcome is Map && outcome['state'] == 'done';
    // Once shutdown starts the queue stays for the exit printout.
    if (_shuttingDown) return const [];
    if (!done || submit.interrupted) {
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
  /// with the size notice when its line is too long. An entry after the
  /// first loses the escape of a leading `//`.
  List<Effect> _dispatchQueue() {
    if (_queue.isEmpty) return const [];
    final text = [
      _queue.first,
      for (final entry in _queue.skip(1)) _literalOf(entry),
    ].join('\n\n');
    final sent = _sendSubmit(text, ids: _queueIds);
    if (sent == null) {
      _returnQueue();
      notice = _withChipHint(Notices.tooLargeToSend);
      return const [];
    }
    _queue.clear();
    _queueBytes = 0;
    _queueIds.clear();
    return [sent];
  }

  void _returnQueue() {
    if (_queue.isEmpty) return;
    final literal = [for (final entry in _queue) _literalOf(entry)]
        .join('\n\n');
    final command = _queue.length == 1 && isCommandEntry(_queue.single);
    final ids = [..._queueIds];
    _queue.clear();
    _queueBytes = 0;
    _queueIds.clear();
    _returnToDraft(_Returned(_queueOrder, literal, command: command), ids);
  }

  /// Puts [returned] at the front of the draft with the steer [ids] it
  /// carries. Texts returned with no edit between keep send order; once the
  /// draft was edited, it stays behind them, a leading `//` losing its
  /// escape. A command entry in front of other text is kept as text.
  void _returnToDraft(_Returned returned, [Iterable<String> ids = const []]) {
    _draftIds.addAll(ids);
    if (_returns.isEmpty || draft.revision != _returnRevision) {
      _returns.clear();
      _frontLength = 0;
      if (draft.text.startsWith('//')) draft.spliceFront(1, '');
    }
    _returns
      ..add(returned)
      ..sort((a, b) => a.order.compareTo(b.order));
    final hasRest = draft.text.length > _frontLength;
    final alone = _returns.length == 1 && !hasRest;
    final front = StringBuffer();
    for (var i = 0; i < _returns.length; i++) {
      if (i > 0) front.write('\n\n');
      final r = _returns[i];
      front.write(i == 0 ? r.front(alone: alone) : r.literal);
    }
    if (hasRest) front.write('\n\n');
    if (_returns.first.command && !alone) notice = Notices.keptAsText;
    draft.spliceFront(_frontLength, front.toString());
    _frontLength = front.length;
    _returnRevision = draft.revision;
  }
}
