/// The screen's rows: the transcript window on top and the dock below it,
/// allocated in one pass from the window size (design D8).
///
/// The layout is a pure function of its input, so a test can check every
/// row the screen would draw without a terminal.
library;

import 'dart:math' as math;

import '../safe_text.dart';

/// The smallest window the client lays out.
const int minimumColumns = 60;
const int minimumRows = 12;

/// The warning drawn below the minimum window.
const windowTooSmallText = 'window too small (60×12 minimum)';

/// Shown when a prompt's target does not fit its rows.
const targetContinues = 'target continues (Ctrl+O)';

/// The most queued messages listed while no prompt is open.
const int maxQueueRows = 3;

/// What a row of the screen is.
enum RowKind {
  transcript,
  queue,
  working,
  promptTitle,
  target,
  preview,
  choice,
  composer,
  status,
  tooSmall,
  detail,
  notice,
}

/// One row of the screen.
final class ScreenRow {
  const ScreenRow(this.kind, this.runs);

  final RowKind kind;
  final List<SafeRun> runs;

  /// The row's text, markers included.
  String get text => rowText(runs);

  @override
  String toString() => '${kind.name}: $text';
}

/// The active prompt as the dock shows it.
final class DockPrompt {
  const DockPrompt({
    required this.key,
    required this.title,
    required this.target,
    this.targetKind = SafeKind.singleLine,
    this.preview = const [],
    required this.choices,
    this.selected = 0,
    this.revision = 0,
    this.targetExtra = const [],
    this.titleSuffix,
    this.sessionChoice,
    this.scope,
  });

  /// The prompt's call key.
  final String key;

  /// The title row: the prompt's kind and tool.
  final String title;

  /// What the prompt is about: a command, a path, a question.
  final String target;

  /// A command or path is one line, markers and all; a question's text may
  /// have several.
  final SafeKind targetKind;

  /// What a write or edit would write, one entry per line.
  final List<String> preview;

  /// The choices, in the engine's order.
  final List<String> choices;

  /// The selected choice.
  final int selected;

  /// The target's revision; a new one asks for a new inspection.
  final int revision;

  /// Rows of the target after [target], each one line: for a command's
  /// session grant, its `program` and `in` rows.
  final List<String> targetExtra;

  /// Kept at the end of the title row however it is cut, such as
  /// ` · table full`.
  final String? titleSuffix;

  /// The index of the session choice, and the grant it would make; the
  /// choice row draws the scope while that choice is selected.
  final int? sessionChoice;
  final SessionScope? scope;
}

/// What a session grant covers, as the choice row draws it (design D8).
sealed class SessionScope {
  const SessionScope();

  /// The scope's identity: the frame log compares it with the scope of the
  /// answer a key would send.
  String get key;
}

/// A command grant: the first [prefix] of [total] words, [words] being the
/// whole argv. An exact grant covers only the identical argv.
final class CommandScope extends SessionScope {
  const CommandScope(this.prefix, this.total, this.words);

  final int prefix;
  final int total;
  final List<String> words;

  bool get exact => prefix == total;

  @override
  String get key => exact ? 'exact:$total' : 'prefix:$prefix/$total';
}

/// A file tool's grant over one path.
final class PathScope extends SessionScope {
  const PathScope(this.tool, this.path);

  final String tool;
  final String path;

  @override
  String get key => 'path:$tool:$path';
}

/// The selection marker before a choice.
const selectedMarker = '▸';

/// The session row when no scope form fits the row.
const scopeTooLongText = 'session · scope too long to show; widen the terminal';

/// Everything the screen is built from.
final class ScreenInput {
  const ScreenInput({
    required this.columns,
    required this.rows,
    required this.status,
    this.working,
    this.queue = const [],
    this.draft = '',
    this.cursor = 0,
    this.prompt,
    this.detail = false,
    this.detailTop = 0,
    this.transcript = const [],
    this.notice,
    this.draftRevision,
  });

  final int columns;
  final int rows;

  /// The status line's text.
  final String status;

  /// The working row's text while a turn runs, else null.
  final String? working;

  /// The queued messages, oldest first.
  final List<String> queue;

  /// The composer's text as drawn, and the cursor's offset in it.
  final String draft;
  final int cursor;

  /// The active prompt, or null.
  final DockPrompt? prompt;

  /// Whether the prompt's detail view covers the screen, and the first of
  /// its rows shown.
  final bool detail;
  final int detailTop;

  /// The transcript's lines; the window shows the last ones that fit.
  final List<List<SafeRun>> transcript;

  /// The dock notice, drawn on its own row above the composer, and the
  /// draft revision the frame draws.
  final String? notice;
  final int? draftRevision;
}

/// The rows of one frame, top to bottom.
final class ScreenFrame {
  ScreenFrame._(
    this.rows, {
    required this.tooSmall,
    this.promptKey,
    this.promptRevision = 0,
    this.columns = 0,
    this.targetFits = true,
    this.detail = false,
    this.targetRows = 0,
    this.detailFrom = 0,
    this.detailTo = 0,
    this.choiceFirst = 0,
    this.promptSelected,
    this.promptScope,
    this.scopeTooLong = false,
    this.notice,
    this.draftRevision,
  });

  final List<ScreenRow> rows;

  /// The notice the frame drew whole on its row, else null; and the draft
  /// revision it drew.
  final String? notice;
  final int? draftRevision;

  /// Whether the window is below the minimum.
  final bool tooSmall;

  /// The prompt this frame draws, its target revision and the width it was
  /// laid out at.
  final String? promptKey;
  final int promptRevision;
  final int columns;

  /// Whether the dock drew the prompt's whole target.
  final bool targetFits;

  /// Whether this is the prompt's detail view.
  final bool detail;

  /// The prompt's target rows at this width, and the range of them the
  /// detail view drew.
  final int targetRows;
  final int detailFrom;
  final int detailTo;

  /// Whether the detail view drew the prompt's whole target.
  bool get detailWhole => detail && detailFrom == 0 && detailTo == targetRows;

  /// The selected choice the dock drew, and the session scope its row drew
  /// (null when it drew none); [scopeTooLong] when the session row drew
  /// [scopeTooLongText].
  final int? promptSelected;
  final String? promptScope;
  final bool scopeTooLong;

  /// The first choice in the choice window.
  final int choiceFirst;

  /// The rows of [kind].
  List<ScreenRow> of(RowKind kind) => [
    for (final r in rows)
      if (r.kind == kind) r,
  ];

  /// The number of rows of [kind].
  int count(RowKind kind) => of(kind).length;

  /// The texts of the rows of [kind].
  List<String> texts(RowKind kind) => [for (final r in of(kind)) r.text];
}

List<SafeRun> _plain(String text) => [SafeRun(text)];

/// The row [text], cut to [width] columns.
List<SafeRun> _row(String text, int width) =>
    wrapRow(safeRow(text), width).first;

/// Lays out one frame of [input].
ScreenFrame layoutScreen(ScreenInput input) {
  final width = input.columns;
  final height = input.rows;
  final status = ScreenRow(RowKind.status, _row(input.status, width));
  if (width < minimumColumns || height < minimumRows) {
    return ScreenFrame._([
      ScreenRow(RowKind.tooSmall, _plain(windowTooSmallText)),
      for (var i = 2; i < height; i++) const ScreenRow(RowKind.tooSmall, []),
      if (height > 1) status,
    ], tooSmall: true);
  }

  final prompt = input.prompt;
  if (prompt != null && input.detail) return _detail(input, prompt, status);

  final running = input.working != null;
  final queued = input.queue.length;

  // The reservations.
  var spare = height - 1 - (running ? 1 : 0) - 1 - 2;
  if (prompt != null) spare -= 3 + (queued > 0 ? 1 : 0);

  // The prompt's target and preview, then its choices.
  var promptRows = <ScreenRow>[];
  var targetFits = true;
  var choiceFirst = 0;
  String? scopeDrawn;
  var scopeTooLong = false;
  if (prompt != null) {
    final target = _targetRows(prompt, width);
    final preview = [
      for (final line in prompt.preview)
        ...safeRows(line, SafeKind.multiLine, width),
    ];
    final room = 1 + spare;
    final body = <ScreenRow>[];
    if (target.length + preview.length <= room) {
      body
        ..addAll([for (final r in target) ScreenRow(RowKind.target, r)])
        ..addAll([for (final r in preview) ScreenRow(RowKind.preview, r)]);
    } else if (target.length < room) {
      final shown = room - 1 - target.length;
      body
        ..addAll([for (final r in target) ScreenRow(RowKind.target, r)])
        ..addAll([
          for (final r in preview.take(shown)) ScreenRow(RowKind.preview, r),
        ])
        ..add(
          ScreenRow(
            RowKind.preview,
            _plain('+${preview.length - shown} rows (Ctrl+O)'),
          ),
        );
    } else {
      targetFits = false;
      body
        ..addAll([
          for (final r in target.take(room - 1)) ScreenRow(RowKind.target, r),
        ])
        ..add(ScreenRow(RowKind.target, _plain(targetContinues)));
    }
    spare -= body.length - 1;

    final choices = _choices(prompt, width, 1 + spare);
    spare -= choices.rows.length - 1;
    choiceFirst = choices.first;
    scopeDrawn = choices.scope;
    scopeTooLong = choices.tooLong;
    if (choices.cut) targetFits = false;
    promptRows = [
      ScreenRow(RowKind.promptTitle, _title(prompt, width)),
      ...body,
      ...choices.rows,
    ];
  }

  // The queue: one row while a prompt is open, else up to three and a count.
  final queueRows = <ScreenRow>[];
  if (queued > 0 && prompt != null) {
    queueRows.add(ScreenRow(RowKind.queue, _plain('$queued queued')));
  } else if (queued > 0) {
    final listed = math.min(queued, maxQueueRows);
    final more = queued - listed;
    final wanted = listed + (more > 0 ? 1 : 0);
    final room = math.min(wanted, spare);
    if (room > 0) {
      // When the rows run short, the count takes the last one.
      final shownItems = room < wanted ? room - 1 : listed;
      for (final text in input.queue.take(shownItems)) {
        queueRows.add(ScreenRow(RowKind.queue, _row('· $text', width)));
      }
      if (queued - shownItems > 0) {
        queueRows.add(
          ScreenRow(RowKind.queue, _plain('+${queued - shownItems} queued')),
        );
      }
      spare -= queueRows.length;
    }
  }

  // The notice: one row above the composer, taken from the transcript.
  final notice = input.notice;
  final noticeRows = <ScreenRow>[];
  String? noticeDrawn;
  if (notice != null && notice.isNotEmpty && spare >= 0) {
    final runs = safeRow(notice);
    noticeRows.add(ScreenRow(RowKind.notice, _row(notice, width)));
    if (runColumns(runs) <= width) noticeDrawn = notice;
    spare -= 1;
  }

  // The composer: one row, up to a third of the screen with no prompt.
  final composerAll = _composer(input.draft, input.cursor, width);
  final maxComposer = prompt == null
      ? math.max(1, math.min(height ~/ 3, 1 + spare))
      : 1;
  final composerHeight = math.min(composerAll.rows.length, maxComposer);
  spare -= composerHeight - 1;
  final firstComposer = math.max(
    0,
    math.min(
      composerAll.cursorRow - composerHeight + 1,
      composerAll.rows.length - composerHeight,
    ),
  );
  final composerRows = [
    for (final r in composerAll.rows.skip(firstComposer).take(composerHeight))
      ScreenRow(RowKind.composer, r),
  ];

  // The transcript window keeps the rest, its last lines at the bottom.
  final transcriptHeight = 2 + spare;
  final lines = [for (final line in input.transcript) ...wrapRow(line, width)];
  final shown = lines.length > transcriptHeight
      ? lines.sublist(lines.length - transcriptHeight)
      : lines;
  final transcriptRows = [
    for (var i = shown.length; i < transcriptHeight; i++)
      const ScreenRow(RowKind.transcript, []),
    for (final r in shown) ScreenRow(RowKind.transcript, r),
  ];

  return ScreenFrame._(
    [
      ...transcriptRows,
      ...queueRows,
      if (running) ScreenRow(RowKind.working, _row(input.working!, width)),
      ...promptRows,
      ...noticeRows,
      ...composerRows,
      status,
    ],
    tooSmall: false,
    notice: noticeDrawn,
    draftRevision: input.draftRevision,
    promptKey: prompt?.key,
    promptRevision: prompt?.revision ?? 0,
    columns: width,
    targetFits: targetFits,
    choiceFirst: choiceFirst,
    promptSelected: prompt?.selected,
    promptScope: scopeDrawn,
    scopeTooLong: scopeTooLong,
  );
}

/// The prompt's target rows: the target, then its extra rows.
List<List<SafeRun>> _targetRows(DockPrompt prompt, int width) => [
  ...safeRows(prompt.target, prompt.targetKind, width),
  for (final line in prompt.targetExtra)
    ...safeRows(line, SafeKind.singleLine, width),
];

/// The title row, cut to [width] with its suffix kept whole.
List<SafeRun> _title(DockPrompt prompt, int width) {
  final suffix = prompt.titleSuffix;
  if (suffix == null) return _row(prompt.title, width);
  final whole = safeRow('${prompt.title}$suffix');
  if (runColumns(whole) <= width) return whole;
  final tail = safeRow(suffix);
  final room = math.max(0, width - runColumns(tail) - 1);
  final head = room == 0
      ? <SafeRun>[]
      : wrapRow(safeRow(prompt.title), room).first;
  return [...head, const SafeRun('…'), ...tail];
}

int _columns(String text) => runColumns(safeRow(text));

/// The session row's text at [width] content columns: the scope, its
/// identity when drawn, and whether a path was cut.
({String text, String? scope, bool cut, bool tooLong}) _sessionLabel(
  SessionScope scope,
  int width,
) {
  switch (scope) {
    case CommandScope(:final prefix, :final total, :final words):
      final head = scope.exact
          ? 'session · exact $total words · any workspace dir: '
          : 'session · prefix $prefix of $total words · any workspace dir: ';
      final room = width - _columns(head);
      if (room >= 1) {
        final shown = StringBuffer();
        var cut = false;
        for (var i = 0; i < prefix; i++) {
          final next = i == 0 ? words[i] : ' ${words[i]}';
          final last = i == prefix - 1;
          // The words so far, and `…` if more follow, must fit.
          final wanted = _columns('$shown$next') + (last ? 0 : 1);
          if (wanted > room) {
            cut = true;
            break;
          }
          shown.write(next);
        }
        final words0 = cut
            ? '${_fitCut(shown.toString(), room - 1)}…'
            : '$shown';
        return (
          text: '$head$words0',
          scope: scope.key,
          cut: false,
          tooLong: false,
        );
      }
      final compact = scope.exact
          ? 'session · exact $total · any workspace dir: …'
          : 'session · prefix $prefix/$total · any workspace dir: …';
      if (_columns(compact) <= width) {
        return (text: compact, scope: scope.key, cut: false, tooLong: false);
      }
      return (text: scopeTooLongText, scope: null, cut: false, tooLong: true);
    case PathScope(:final tool, :final path):
      final head = 'session · $tool ';
      final room = width - _columns(head);
      if (_columns(path) <= room) {
        return (
          text: '$head$path',
          scope: scope.key,
          cut: false,
          tooLong: false,
        );
      }
      return (
        text: '$head${cutPathMiddle(path, room)}',
        scope: scope.key,
        cut: true,
        tooLong: false,
      );
  }
}

/// [text] cut to at most [width] columns.
String _fitCut(String text, int width) {
  if (width <= 0) return '';
  if (_columns(text) <= width) return text;
  return rowText(wrapRow(safeRow(text), width).first);
}

/// [path] cut in the middle with `…` to fit [width] columns: at most two
/// leading segments, `…`, then the last segment, fewer leading segments as
/// needed, and the last segment cut from its start when even `…/` and it do
/// not fit.
String cutPathMiddle(String path, int width) {
  if (_columns(path) <= width) return path;
  final segments = path.split('/');
  final last = segments.last;
  final leading = segments.length - 1;
  for (var h = math.min(2, leading - 1); h >= 1; h--) {
    final candidate = '${segments.take(h).join('/')}/…/$last';
    if (_columns(candidate) <= width) return candidate;
  }
  final bare = '…/$last';
  if (leading > 0 && _columns(bare) <= width) return bare;
  // Keep the end of the last segment.
  final runes = last.runes.toList();
  for (var start = 0; start < runes.length; start++) {
    final candidate = '…${String.fromCharCodes(runes.skip(start))}';
    if (_columns(candidate) <= width) return candidate;
  }
  return '…';
}

/// The choice rows: one line when every choice fits on it, otherwise one
/// row each in a window of at most [room] rows that keeps the selection in
/// view.
({List<ScreenRow> rows, int first, String? scope, bool cut, bool tooLong})
_choices(DockPrompt prompt, int width, int room) {
  String lead(int i) =>
      '${i == prompt.selected ? selectedMarker : ' '} ${i + 1} ';
  String? scope;
  var cut = false;
  var tooLong = false;
  String text(int i) {
    final session = prompt.scope;
    if (i == prompt.sessionChoice && i == prompt.selected && session != null) {
      final label = _sessionLabel(session, width - _columns(lead(i)));
      scope = label.scope;
      cut = label.cut;
      tooLong = label.tooLong;
      return label.text;
    }
    return prompt.choices[i];
  }

  final labels = [
    for (var i = 0; i < prompt.choices.length; i++) '${lead(i)}${text(i)}',
  ];
  final line = labels.join('  ');
  if (_columns(line) <= width) {
    return (
      rows: [ScreenRow(RowKind.choice, safeRow(line))],
      first: 0,
      scope: scope,
      cut: cut,
      tooLong: tooLong,
    );
  }
  final count = prompt.choices.length;
  final shown = math.min(count, room);
  final first = math.max(
    0,
    math.min(prompt.selected - shown + 1, count - shown),
  );
  return (
    rows: [
      for (var i = first; i < first + shown; i++)
        ScreenRow(RowKind.choice, _row(labels[i], width)),
    ],
    first: first,
    scope: scope,
    cut: cut,
    tooLong: tooLong,
  );
}

/// The composer's rows, `> ` before the first line and two spaces before
/// the others, and the row holding the cursor.
({List<List<SafeRun>> rows, int cursorRow}) _composer(
  String draft,
  int cursor,
  int width,
) {
  final rows = <List<SafeRun>>[];
  var cursorRow = 0;
  var at = 0;
  final lines = draft.split('\n');
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    final lead = i == 0 ? '> ' : '  ';
    final wrapped = wrapRow([SafeRun(lead), ...safeRow(line)], width);
    if (cursor >= at && cursor <= at + line.length) {
      final before = wrapRow([
        SafeRun(lead),
        ...safeRow(line.substring(0, cursor - at)),
      ], width);
      cursorRow = rows.length + before.length - 1;
    }
    rows.addAll(wrapped);
    at += line.length + 1;
  }
  return (rows: rows, cursorRow: cursorRow);
}

/// The detail view: the prompt's title, whole target and preview over the
/// whole screen but the status line, from row [ScreenInput.detailTop].
ScreenFrame _detail(ScreenInput input, DockPrompt prompt, ScreenRow status) {
  final width = input.columns;
  final room = input.rows - 1;
  final target = _targetRows(prompt, width);
  final content = [
    ScreenRow(RowKind.detail, _title(prompt, width)),
    for (final r in target) ScreenRow(RowKind.detail, r),
    for (final line in prompt.preview)
      for (final r in safeRows(line, SafeKind.multiLine, width))
        ScreenRow(RowKind.detail, r),
  ];
  final top = detailTopFor(content.length, room, input.detailTop);
  final shown = content.skip(top).take(room).toList();
  // Content row 1 + i is target row i.
  final from = (top - 1).clamp(0, target.length);
  final to = (top + shown.length - 1).clamp(0, target.length);
  return ScreenFrame._(
    [
      ...shown,
      for (var i = shown.length; i < room; i++)
        const ScreenRow(RowKind.detail, []),
      status,
    ],
    tooSmall: false,
    promptKey: prompt.key,
    promptRevision: prompt.revision,
    columns: width,
    detail: true,
    targetRows: target.length,
    detailFrom: from < to ? from : 0,
    detailTo: from < to ? to : 0,
  );
}

/// The detail view's first row for a wanted [top], kept so the last page
/// fills the screen.
int detailTopFor(int content, int room, int top) =>
    top.clamp(0, math.max(0, content - room));

/// The detail view's rows at [columns]×[rows]: its title, target and
/// preview.
int detailRowsOf(DockPrompt prompt, int columns) =>
    1 +
    _targetRows(prompt, columns).length +
    [
      for (final line in prompt.preview)
        ...safeRows(line, SafeKind.multiLine, columns),
    ].length;
