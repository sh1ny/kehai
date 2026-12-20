/// The fullscreen client's model (design D5): the tree mirror, the draft,
/// the queue, pending sends, recall and the dock notice.
///
/// It changes only through [ClientModel.handle], [ClientModel.applyEvent]
/// and the few calls a view or the client loop makes, and it answers with
/// effects for the caller to carry out. It does no I/O of its own and writes
/// no file: recall reads the pending sends and the mirror (design D20).
library;

import 'dart:convert';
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
import '../safe_text.dart' show SafeKind, SafeRun, runColumns, safeRow, wrapRow;
import '../view/dock_layout.dart';
import 'draft.dart';
import 'result_loader.dart';
import 'search.dart';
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

/// A client command's own view: `/model`, `/effort`, `/sense`, `/context`.
final class CommandOverlay extends Overlay {
  const CommandOverlay(this.name);

  final String name;
}

/// The active prompt's detail view: its whole target and preview.
final class DetailOverlay extends Overlay {
  const DetailOverlay(this.key);

  /// The prompt it shows.
  final String key;
}

/// How long a drawn prompt waits before Enter, a number or Esc counts for
/// it (design D8).
const armingDelay = Duration(milliseconds: 300);

/// The names the client resolves itself; they shadow workspace commands.
const clientCommands = ['sense', 'context', 'model', 'effort', 'help', 'quit'];

/// The shared budget of the draft, queue, pending sends and cleared-draft
/// slot.
const draftBudgetBytes = 4 * 1024 * 1024;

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
  ///
  /// [clock] is the client's clock; the arming delay, the working row's
  /// elapsed time and the copy deadlines read it. Copies go through
  /// [clipboard]; [outputLost] runs when the terminal output is given up.
  ClientModel({
    required this.idBase,
    Set<NewlineKey>? qualifiedNewlines,
    Duration Function()? clock,
    this.columns = 80,
    this.rows = 24,
    this._clipboard = const NoClipboard(),
    this._outputLost,
  }) : _qualified = qualifiedNewlines,
       _clock = clock ?? _stopwatchClock();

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

  static Duration Function() _stopwatchClock() {
    final watch = Stopwatch()..start();
    return () => watch.elapsed;
  }

  final Duration Function() _clock;

  /// The window size.
  int columns;
  int rows;

  /// The model and session the engine's `hello` named.
  String? modelName;
  String? session;

  /// The engine's prompts: the active one and those waiting behind it.
  final PromptState prompts = PromptState();
  int _selected = 0;
  Duration? _promptDrawnAt;
  bool _targetFits = true;
  ({String key, int revision, int columns})? _inspected;

  Duration? _runningSince;

  final String idBase;
  final Set<NewlineKey>? _qualified;
  var _requests = 0;

  /// The engine's tree, as last sent.
  final TreeMirror mirror = TreeMirror();

  /// The `result` reads of card output.
  late final ResultLoader loader = ResultLoader(clock: _clock);

  /// The transcript, built from [mirror] and the stream.
  late final Transcript transcript = Transcript(
    loader: loader,
    blocks: () => blocksOf(mirror, streams: _streams, elapsed: _elapsed),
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
  List<Effect> handle(InputEvent event) => [
    ..._handle(event),
    ..._viewEffects(),
  ];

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
    if (layer == InputLayer.tooSmall) {
      return routed.action == KeyAction.cancel ? dispatch(routed) : const [];
    }
    if (layer == InputLayer.overlay) {
      if (routed.action == KeyAction.escape ||
          (routed.action == KeyAction.detailOrFold &&
              overlay is DetailOverlay)) {
        _closeOverlay();
      }
      return const [];
    }
    if (layer == InputLayer.prompt) return _promptAction(routed);
    if (searchOpen) return _searchAction(routed);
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
    if (prompts.active != null) return InputLayer.prompt;
    return InputLayer.composer;
  }

  /// Whether the window is below the minimum.
  bool get tooSmall => columns < minimumColumns || rows < minimumRows;

  /// The window has a new size.
  void resize(int columns, int rows) {
    this.columns = columns;
    this.rows = rows;
  }

  void _closeOverlay() {
    // Closing an overlay over a prompt starts its arming delay again.
    if (overlay is DetailOverlay) _promptDrawnAt = null;
    overlay = null;
  }

  // Prompts.

  List<Effect> _promptAction(RoutedAction action) {
    final prompt = prompts.active!;
    final choices = _choicesOf(prompt);
    switch (action.action) {
      case KeyAction.selectPrevious:
        if (_selected > 0) _selected--;
      case KeyAction.selectNext:
        if (_selected < choices.length - 1) _selected++;
      case KeyAction.detailOrFold:
        overlay = DetailOverlay(prompt.key);
      case KeyAction.choose:
        if (_selected < choices.length) return _answer(choices[_selected]);
      case KeyAction.chooseNumber:
        final index = (action.number ?? 0) - 1;
        if (index >= 0 && index < choices.length) {
          _selected = index;
          return _answer(choices[index]);
        }
      case KeyAction.escape:
        if (prompt.kind == 'permission') return _answer('deny');
      case KeyAction.cancel:
        return dispatch(action);
      default:
        break;
    }
    return const [];
  }

  /// Whether a key counts for the active prompt now: a frame drew it at
  /// least [armingDelay] ago and no answer is in flight.
  bool get _armed {
    final drawn = _promptDrawnAt;
    return drawn != null &&
        prompts.inFlight == null &&
        _clock() - drawn >= armingDelay;
  }

  /// Whether the active prompt's whole target has been drawn: in the dock,
  /// or in written detail-view frames for its revision and the width.
  bool get _targetSeen {
    if (_targetFits) return true;
    final prompt = prompts.active;
    final seen = _inspected;
    return prompt != null &&
        seen != null &&
        seen.key == prompt.key &&
        seen.revision == _revisionOf(prompt) &&
        seen.columns == columns;
  }

  List<Effect> _answer(String text) {
    final prompt = prompts.active;
    if (prompt == null || !_armed) return const [];
    if (text.startsWith('allow') && !_targetSeen) return const [];
    prompts.markSent();
    return [
      SendCommand({'type': 'answer', 'key': prompt.key, 'text': text}),
    ];
  }

  void _promptChanged() {
    _selected = 0;
    _promptDrawnAt = null;
    _targetFits = true;
    _inspected = null;
    if (overlay is DetailOverlay) overlay = null;
  }

  static List<String> _choicesOf(OpenPrompt prompt) {
    final choices = prompt.input['choices'];
    if (choices is List<Object?>) return [for (final c in choices) '$c'];
    return prompt.kind == 'permission' ? const ['allow', 'deny'] : const [];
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
        choices: choices,
        selected: _selected,
        revision: _revisionOf(prompt),
      );
    }
    final input = prompt.input;
    final resolved = input['target'];
    final cwd = input['cwd'];
    final outside = input['outside'] == true;
    final String target;
    if (resolved is String && resolved.isNotEmpty) {
      target = outside ? '$resolved (outside the workspace)' : resolved;
    } else {
      final argument = argumentText(input) ?? '';
      target = cwd is String && cwd.isNotEmpty
          ? '$argument  in $cwd'
          : argument;
    }
    return DockPrompt(
      key: prompt.key,
      title: 'permission: ${prompt.tool}',
      target: target,
      preview: [for (final line in promptBody(prompt.tool, input)) line.raw],
      choices: [
        for (final c in choices)
          c == 'allow-session' ? 'allow for this session' : c,
      ],
      selected: _selected,
      revision: _revisionOf(prompt),
    );
  }

  /// The working row's text while a turn runs, else null.
  String? get workingText {
    final since = _runningSince;
    if (since == null) return null;
    return 'working ${(_clock() - since).inSeconds}s · Esc to stop';
  }

  /// The status line's text.
  String get statusText => [
    'kehai',
    ?modelName,
    if (session case final id?) 'session $id',
  ].join(' · ');

  /// What the screen draws now: [transcript] rows when given, else one
  /// frame of the transcript. A frame scans a slice of the search, wraps
  /// the visible rows within its budget, then a slice of the rest.
  ScreenInput screenInput({List<List<SafeRun>>? transcript}) {
    if (transcript != null) return _input(transcript);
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
    queue: queue,
    draft: draft.drawn,
    cursor: draft.drawnCursor,
    prompt: dockPrompt,
    detail: overlay is DetailOverlay,
    transcript: transcript,
  );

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

  /// A frame finished writing: an accepted selection is now drawn, and
  /// [frame], when given, is what the terminal shows.
  List<Effect> frameWritten([ScreenFrame? frame]) {
    if (frame != null) _drew(frame);
    if (!_selectionAccepted) return const [];
    _selectionAccepted = false;
    _selectionOutstanding = false;
    if (!_dispatchPending) return const [];
    _dispatchPending = false;
    return _dispatchQueue();
  }

  void _drew(ScreenFrame frame) {
    final prompt = prompts.active;
    if (prompt == null || frame.promptKey != prompt.key) return;
    final revision = _revisionOf(prompt);
    if (overlay is DetailOverlay) {
      if (frame.detailWhole &&
          frame.promptRevision == revision &&
          frame.columns == columns) {
        _inspected = (key: prompt.key, revision: revision, columns: columns);
      }
      return;
    }
    _targetFits = frame.targetFits;
    _promptDrawnAt ??= _clock();
  }

  // Engine events.

  /// Applies one engine event and returns the effects.
  List<Effect> applyEvent(Map<String, Object?> event) => [
    ..._applyEvent(event),
    ..._viewEffects(),
  ];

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
        return const [];
      case 'prompt':
        final prompt = OpenPrompt.fromJson(event['item']);
        if (prompt != null && prompts.offer(prompt)) _promptChanged();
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
    } else {
      _runningSince ??= _clock();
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
    if (to != null && to == prompts.inFlight) {
      prompts.refused();
      final message = event['message'];
      if (message is String) notice = message;
      return;
    }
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
