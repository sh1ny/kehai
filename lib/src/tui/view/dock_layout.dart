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
}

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
    this.transcript = const [],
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

  /// Whether the prompt's detail view covers the screen.
  final bool detail;

  /// The transcript's lines; the window shows the last ones that fit.
  final List<List<SafeRun>> transcript;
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
    this.detailWhole = false,
    this.choiceFirst = 0,
  });

  final List<ScreenRow> rows;

  /// Whether the window is below the minimum.
  final bool tooSmall;

  /// The prompt this frame draws, its target revision and the width it was
  /// laid out at.
  final String? promptKey;
  final int promptRevision;
  final int columns;

  /// Whether the dock drew the prompt's whole target.
  final bool targetFits;

  /// Whether the detail view drew the prompt's whole target.
  final bool detailWhole;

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
  if (prompt != null) {
    final target = safeRows(prompt.target, prompt.targetKind, width);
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
    promptRows = [
      ScreenRow(RowKind.promptTitle, _row(prompt.title, width)),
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
      ...composerRows,
      status,
    ],
    tooSmall: false,
    promptKey: prompt?.key,
    promptRevision: prompt?.revision ?? 0,
    columns: width,
    targetFits: targetFits,
    choiceFirst: choiceFirst,
  );
}

/// The choice rows: one line when every choice fits on it, otherwise one
/// row each in a window of at most [room] rows that keeps the selection in
/// view.
({List<ScreenRow> rows, int first}) _choices(
  DockPrompt prompt,
  int width,
  int room,
) {
  String label(int i) =>
      '${i == prompt.selected ? '>' : ' '}${i + 1} ${prompt.choices[i]}';
  final line = [for (var i = 0; i < prompt.choices.length; i++) label(i)]
      .join('  ');
  if (runColumns(safeRow(line)) <= width) {
    return (rows: [ScreenRow(RowKind.choice, safeRow(line))], first: 0);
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
        ScreenRow(RowKind.choice, _row(label(i), width)),
    ],
    first: first,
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
/// whole screen but the status line.
ScreenFrame _detail(ScreenInput input, DockPrompt prompt, ScreenRow status) {
  final width = input.columns;
  final room = input.rows - 1;
  final target = safeRows(prompt.target, prompt.targetKind, width);
  final content = [
    ScreenRow(RowKind.detail, _row(prompt.title, width)),
    for (final r in target) ScreenRow(RowKind.detail, r),
    for (final line in prompt.preview)
      for (final r in safeRows(line, SafeKind.multiLine, width))
        ScreenRow(RowKind.detail, r),
  ];
  final whole = 1 + target.length <= room;
  final shown = content.take(room).toList();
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
    detailWhole: whole,
  );
}
