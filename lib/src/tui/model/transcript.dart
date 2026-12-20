/// The transcript (design D6): blocks built from the tree mirror and the
/// stream, their wrapped rows cached per block and width, and the window
/// of rows the screen shows.
///
/// Only the rows near the window are built: the window walks the blocks
/// from the end and stops one window above the visible rows. Card output
/// comes from the [ResultLoader]; the window names the units it shows and
/// the ones one window above and below, which become the loader's view.
library;

import 'dart:math' as math;

import '../../client/mirror.dart';
import '../../client/render.dart' show argumentText;
import '../safe_text.dart';
import 'result_loader.dart';

/// The row under an unfolded card's line that is not loaded yet.
const loadingText = 'loading…';

/// The row under a line the engine cut.
const lineCutRow = lineCutText;

/// The folded card's hint for [hidden] lines before the first shown.
String hiddenLinesText(int hidden) => '+$hidden lines (Ctrl+O)';

/// The row shown when a unit's read failed with [reason].
String unavailableText(String reason) => 'output unavailable: $reason';

/// What a block is.
enum BlockKind {
  /// An exchange's prompt.
  prompt,

  /// A steer listed on a step.
  steer,

  /// A step's text.
  text,

  /// A tool call.
  card,
}

/// The facts a card shows about its call.
final class CardFacts {
  const CardFacts({
    required this.tool,
    required this.argument,
    required this.status,
    required this.label,
    this.summary,
    this.reason,
    this.handle,
    this.elapsed,
  });

  /// The tool's name.
  final String tool;

  /// The call's main argument, or empty.
  final String argument;

  /// The lifecycle status: `pending`, `running`, `settled`, `failed` or
  /// `cancelled`.
  final String status;

  /// The foot's status: `failed`, else the envelope, else the status.
  final String label;

  /// The call's summary, or null.
  final String? summary;

  /// Why the call failed, or null.
  final String? reason;

  /// The result handle, or null for a call without a result.
  final String? handle;

  /// The time between the start and the end this client saw, or null.
  final Duration? elapsed;

  /// Whether the call has not settled.
  bool get running => status == 'pending' || status == 'running';

  @override
  bool operator ==(Object other) =>
      other is CardFacts &&
      other.tool == tool &&
      other.argument == argument &&
      other.status == status &&
      other.label == label &&
      other.summary == summary &&
      other.reason == reason &&
      other.handle == handle &&
      other.elapsed == elapsed;

  @override
  int get hashCode => Object.hash(
    tool,
    argument,
    status,
    label,
    summary,
    reason,
    handle,
    elapsed,
  );
}

/// One block of the transcript.
final class Block {
  const Block({
    required this.key,
    required this.kind,
    required this.title,
    required this.text,
    required this.active,
    this.card,
  });

  /// The tree path the block comes from.
  final String key;

  final BlockKind kind;

  /// The block's first row: `you`, `you (steer, step N)`, or empty.
  final String title;

  /// The block's text; empty for a card.
  final String text;

  /// Whether the node is still `running`.
  final bool active;

  /// A card's facts, or null.
  final CardFacts? card;

  /// Whether the node's state is terminal.
  bool get settled => !active;

  @override
  bool operator ==(Object other) =>
      other is Block &&
      other.key == key &&
      other.kind == kind &&
      other.title == title &&
      other.text == text &&
      other.active == active &&
      other.card == card;

  @override
  int get hashCode => Object.hash(key, kind, title, text, active, card);
}

/// The blocks of [mirror]'s tree in tree order: per exchange its prompt,
/// then per step its steers, its text and its calls in output order.
///
/// A step with no committed text shows [streams] for its turn. [elapsed]
/// gives the time the client saw each call take, by call key.
List<Block> blocksOf(
  TreeMirror mirror, {
  Map<int, String> streams = const {},
  Map<String, Duration> elapsed = const {},
}) {
  if (!mirror.isValid) return const [];
  final exchanges = _map(mirror.get('body/exchanges'));
  final steps = _map(mirror.get('body/steps'));
  final calls = _map(mirror.get('body/calls'));
  final stepsOf = <String, List<String>>{};
  for (final key in steps.keys.toList()..sort()) {
    final exchange = _map(steps[key])['exchange'];
    if (exchange is String) (stepsOf[exchange] ??= []).add(key);
  }
  final blocks = <Block>[];
  for (final key in exchanges.keys.toList()..sort()) {
    final node = _map(exchanges[key]);
    final prompt = node['prompt'];
    blocks.add(
      Block(
        key: 'body/exchanges/$key',
        kind: BlockKind.prompt,
        title: 'you',
        text: prompt is String ? prompt : '',
        active: node['state'] == 'running',
      ),
    );
    for (final stepKey in stepsOf[key] ?? const <String>[]) {
      blocks.addAll(
        _stepBlocks(stepKey, _map(steps[stepKey]), calls, streams, elapsed),
      );
    }
  }
  return blocks;
}

Iterable<Block> _stepBlocks(
  String key,
  Map<String, Object?> step,
  Map<String, Object?> calls,
  Map<int, String> streams,
  Map<String, Duration> elapsed,
) sync* {
  final turn = int.tryParse(key.startsWith('s-') ? key.substring(2) : key);
  final steers = step['steers'];
  if (steers is List) {
    for (var i = 0; i < steers.length; i++) {
      final text = _map(steers[i])['text'];
      if (text is! String) continue;
      yield Block(
        key: 'body/steps/$key/steers/$i',
        kind: BlockKind.steer,
        title: 'you (steer, step ${turn ?? key})',
        text: text,
        active: false,
      );
    }
  }
  final output = step['output'];
  final items = output is List ? output : const <Object?>[];
  final committed = [
    for (final item in items)
      if (_map(item) case {'type': 'text', 'text': final String text}) text,
  ];
  final text = committed.isNotEmpty
      ? committed.join()
      : (turn == null ? null : streams[turn]) ?? '';
  if (text.isNotEmpty) {
    yield Block(
      key: 'body/steps/$key',
      kind: BlockKind.text,
      title: '',
      text: text,
      active: step['state'] == 'running',
    );
  }
  for (final item in items) {
    final callKey = _map(item)['call'];
    if (_map(item)['type'] != 'call' || callKey is! String) continue;
    final node = _map(calls[callKey]);
    if (node.isEmpty) continue;
    yield Block(
      key: 'body/calls/$callKey',
      kind: BlockKind.card,
      title: '',
      text: '',
      active: node['status'] == 'pending' || node['status'] == 'running',
      card: _facts(node, elapsed[callKey]),
    );
  }
}

CardFacts _facts(Map<String, Object?> node, Duration? elapsed) {
  final status = '${node['status'] ?? 'pending'}';
  final envelope = node['envelope'];
  final summary = node['summary'];
  final reason = node['reason'];
  final handle = _map(node['result'])['handle'];
  return CardFacts(
    tool: '${node['tool'] ?? ''}',
    argument: argumentText(node['input']) ?? '',
    status: status,
    label: switch (status) {
      'failed' || 'pending' || 'running' => status,
      _ when envelope is String => envelope,
      _ => status,
    },
    summary: summary is String ? summary : null,
    reason: reason is String ? reason : null,
    handle: handle is String ? handle : null,
    elapsed: elapsed,
  );
}

Map<String, Object?> _map(Object? value) =>
    value is Map<String, Object?> ? value : const {};

/// One row of the transcript: its runs, and for card output the unit and
/// line it shows.
final class TranscriptRow {
  const TranscriptRow(this.runs, {this.unit, this.line});

  final List<SafeRun> runs;

  /// The unit whose output the row shows, or null.
  final UnitKey? unit;

  /// The output line the row shows, or null.
  final int? line;

  /// The row's plain text.
  String get text => rowText(runs);
}

/// The rows the screen shows and the units around them.
final class TranscriptWindow {
  const TranscriptWindow({
    required this.rows,
    required this.width,
    required this.visible,
    required this.nearby,
    required this.above,
    required this.below,
  });

  /// The visible rows, top to bottom.
  final List<TranscriptRow> rows;

  final int width;

  /// The units with a visible row, top to bottom, each with its first
  /// visible line.
  final List<ViewUnit> visible;

  /// The units within one window above or below the visible rows.
  final List<UnitKey> nearby;

  /// The rows above the window: measured where built, estimated from line
  /// counts where not loaded. The scroll bar's position.
  final int above;

  /// The rows below the window.
  final int below;

  /// The loader's view for this window.
  LoaderView get loaderView =>
      LoaderView(width: width, visible: visible, nearby: nearby);
}

/// The transcript: its blocks, their cached rows and the window.
final class Transcript {
  /// A transcript whose blocks come from [blocks] and whose card output
  /// comes from [loader].
  Transcript({required this.loader, required List<Block> Function() blocks})
    : _source = blocks;

  final ResultLoader loader;
  final List<Block> Function() _source;

  List<Block>? _blocks;

  /// Whether cards are folded; Ctrl+O toggles all of them.
  bool folded = true;

  /// The top visible row while scrolled up; null follows the end.
  _Anchor? _anchor;
  int _width = 80;
  int _height = 1;

  final Map<String, _Cached> _blockRows = {};
  final Map<UnitKey, _Cached> _unitRows = {};
  final Map<String, _Cached> _cardRows = {};

  /// The last window laid out, or null.
  TranscriptWindow? lastWindow;

  /// The blocks, built again after [invalidate].
  List<Block> get blocks => _blocks ??= _source();

  /// The tree or the stream changed: the blocks are built again.
  void invalidate() => _blocks = null;

  /// Whether the window follows the end.
  bool get following => _anchor == null;

  /// Scrolls [rows] up (positive) or down (negative). Reaching the end
  /// follows it again.
  void scrollBy(int rows) => _inPass(() {
    final all = blocks;
    final top = _top(all);
    if (top == null || rows == 0) return;
    final moved = rows > 0 ? _up(all, top, rows) : _down(all, top, -rows);
    _anchor = _countFrom(all, moved, _height) < _height
        ? null
        : _anchorAt(all, moved);
  });

  /// Scrolls to the first row.
  void scrollToTop() => _inPass(() {
    final all = blocks;
    final first = _down(all, (0, -1), 1);
    _anchor = all.isEmpty || _countFrom(all, first, _height) < _height
        ? null
        : _anchorAt(all, first);
  });

  /// Follows the end again.
  void follow() => _anchor = null;

  /// Toggles every card between folded and unfolded.
  void toggleFold() => folded = !folded;

  /// The units whose rows are built from held lines: the measured ones.
  Iterable<UnitKey> get measured =>
      _unitRows.entries.where((e) => e.value.measured).map((e) => e.key);

  /// Rows already looked up in this pass, by block; null between passes.
  Map<String, List<TranscriptRow>>? _pass;

  /// Runs [body] as one pass: a block's rows are looked up once in it.
  T _inPass<T>(T Function() body) {
    if (_pass != null) return body();
    _pass = {};
    try {
      return body();
    } finally {
      _pass = null;
    }
  }

  /// The rows of [block] at [width].
  List<TranscriptRow> rowsOf(Block block, int width) {
    final pass = _pass;
    if (pass == null || width != _width) return _rowsOf(block, width);
    return pass[block.key] ??= _rowsOf(block, width);
  }

  List<TranscriptRow> _rowsOf(Block block, int width) {
    final card = block.card;
    if (card != null) return _card(block, card, width);
    final signature = (block, width);
    final cached = _blockRows[block.key];
    if (cached != null && cached.signature == signature) return cached.rows;
    final rows = switch (block.kind) {
      BlockKind.prompt || BlockKind.steer => [
        ..._plain(block.title, width),
        for (final row in safeRows(block.text, SafeKind.multiLine, width))
          TranscriptRow(row),
      ],
      _ => [
        for (final row in safeRows(block.text, SafeKind.multiLine, width))
          TranscriptRow(row),
      ],
    };
    _blockRows[block.key] = _Cached(signature, rows);
    return rows;
  }

  /// The window of [height] rows at [width]: the rows from the top row
  /// down, and the units within one window above and below them. Only the
  /// blocks near the window are laid out.
  TranscriptWindow window(int width, int height) {
    _width = width;
    return _inPass(() => _window(width, height));
  }

  TranscriptWindow _window(int width, int height) {
    _height = math.max(1, height);
    final all = blocks;
    _prune(all);
    var top = _top(all);
    if (top != null &&
        _anchor != null &&
        _countFrom(all, top, _height) < _height) {
      _anchor = null;
      top = _top(all);
    }
    if (top == null) {
      final empty = TranscriptWindow(
        rows: const [],
        width: width,
        visible: const [],
        nearby: const [],
        above: 0,
        below: 0,
      );
      return lastWindow = empty;
    }
    final visibleRows = _collect(all, top, _height);
    final bottom = _down(all, top, visibleRows.length - 1);
    final aboveRows = _collect(all, _up(all, top, _height), _height)
      ..length = math.min(_height, _distance(all, _up(all, top, _height), top));
    final belowRows = _countFrom(all, bottom, 2) < 2
        ? const <TranscriptRow>[]
        : _collect(all, _down(all, bottom, 1), _height);

    final firstVisible = <UnitKey, int?>{};
    for (final row in visibleRows) {
      final unit = row.unit;
      if (unit == null) continue;
      final line = row.line;
      if (!firstVisible.containsKey(unit)) {
        firstVisible[unit] = line;
      } else if (line != null) {
        final seen = firstVisible[unit];
        if (seen == null || line < seen) firstVisible[unit] = line;
      }
    }
    final nearby = <UnitKey>{
      for (final row in [...aboveRows, ...belowRows])
        if (row.unit case final unit? when !firstVisible.containsKey(unit))
          unit,
    };
    return lastWindow = TranscriptWindow(
      rows: visibleRows,
      width: width,
      visible: [
        for (final MapEntry(:key, :value) in firstVisible.entries)
          ViewUnit(key, firstVisible: key.isTail ? null : value),
      ],
      nearby: nearby.toList(),
      above: _heightBefore(all, top.$1) + top.$2,
      below: _heightAfter(all, bottom),
    );
  }

  /// The top visible row: the anchor's row, or the end's window.
  _Position? _top(List<Block> all) {
    if (all.isEmpty) return null;
    final anchor = _anchor;
    if (anchor != null) {
      final found = _find(all, anchor);
      if (found != null) return found;
      _anchor = null;
    }
    final lastBlock = all.length - 1;
    final last = (lastBlock, rowsOf(all[lastBlock], _width).length - 1);
    return _up(all, last, _height - 1);
  }

  /// [position] moved [n] rows up, stopping at the first row.
  _Position _up(List<Block> all, _Position position, int n) {
    var (block, row) = position;
    while (n > 0) {
      if (row >= n) return (block, row - n);
      n -= row + 1;
      if (block == 0) return (0, 0);
      block--;
      row = rowsOf(all[block], _width).length - 1;
      if (row < 0) {
        row = 0;
        n++;
      }
    }
    return (block, row);
  }

  /// [position] moved [n] rows down, stopping at the last row.
  _Position _down(List<Block> all, _Position position, int n) {
    var (block, row) = position;
    var length = block < 0 ? 0 : rowsOf(all[block], _width).length;
    while (n > 0) {
      final left = length - 1 - row;
      if (left >= n) return (block, row + n);
      n -= left;
      if (block == all.length - 1) return (block, length - 1);
      block++;
      row = -1;
      length = rowsOf(all[block], _width).length;
    }
    return (block, row);
  }

  /// Up to [limit] rows from [position] down.
  List<TranscriptRow> _collect(List<Block> all, _Position position, int limit) {
    final out = <TranscriptRow>[];
    var (block, row) = position;
    while (out.length < limit && block < all.length) {
      final rows = rowsOf(all[block], _width);
      final take = math.min(rows.length - row, limit - out.length);
      if (take > 0) out.addAll(rows.getRange(row, row + take));
      block++;
      row = 0;
    }
    return out;
  }

  /// The rows from [position] to the end, counted up to [limit].
  int _countFrom(List<Block> all, _Position position, int limit) {
    var count = 0;
    var (block, row) = position;
    while (count < limit && block < all.length) {
      count += rowsOf(all[block], _width).length - row;
      block++;
      row = 0;
    }
    return math.min(count, limit);
  }

  /// The rows from [from] down to just before [to].
  int _distance(List<Block> all, _Position from, _Position to) {
    if (from.$1 == to.$1) return to.$2 - from.$2;
    var count = rowsOf(all[from.$1], _width).length - from.$2;
    for (var b = from.$1 + 1; b < to.$1; b++) {
      count += rowsOf(all[b], _width).length;
    }
    return count + to.$2;
  }

  /// The height of the blocks before [block]: measured where laid out,
  /// one row each where not.
  int _heightBefore(List<Block> all, int block) {
    var height = 0;
    for (var b = 0; b < block; b++) {
      height += _heightOf(all[b]);
    }
    return height;
  }

  /// The rows after [position].
  int _heightAfter(List<Block> all, _Position position) {
    var height = rowsOf(all[position.$1], _width).length - 1 - position.$2;
    for (var b = position.$1 + 1; b < all.length; b++) {
      height += _heightOf(all[b]);
    }
    return height;
  }

  int _heightOf(Block block) {
    if (block.card != null) {
      return _cardRows[block.key]?.rows.length ?? 1;
    }
    return _blockRows[block.key]?.rows.length ?? 1;
  }

  /// The anchor for the row at [position].
  _Anchor _anchorAt(List<Block> all, _Position position) {
    final (block, index) = position;
    final rows = rowsOf(all[block], _width);
    final row = rows[index];
    final unit = row.unit;
    var sub = 0;
    if (unit != null) {
      while (index - sub - 1 >= 0 &&
          rows[index - sub - 1].unit == unit &&
          rows[index - sub - 1].line == row.line) {
        sub++;
      }
    }
    final starts = _cardRows[all[block].key]?.starts.values;
    final firstUnit = starts == null || starts.isEmpty
        ? -1
        : starts.reduce(math.min);
    return _Anchor(
      all[block].key,
      unit: unit,
      line: row.line,
      sub: sub,
      fromTop: index,
      fromBottom: rows.length - 1 - index,
      beforeUnits: firstUnit < 0 || index < firstUnit,
    );
  }

  /// The anchor's row now, or null when its block is gone.
  _Position? _find(List<Block> all, _Anchor anchor) {
    final block = all.indexWhere((b) => b.key == anchor.block);
    if (block < 0) return null;
    final rows = rowsOf(all[block], _width);
    if (rows.isEmpty) return (block, 0);
    final unit = anchor.unit;
    final start = _cardRows[anchor.block]?.starts[unit];
    if (unit != null && start != null) {
      final line = anchor.line;
      final first = rows.indexWhere(
        (r) =>
            r.unit != unit ||
            (line == null ? r.line == null : (r.line ?? 0) >= line),
        start,
      );
      if (first >= 0 && rows[first].unit == unit) {
        var index = first;
        if (rows[first].line == line) {
          for (var i = 0; i < anchor.sub; i++) {
            final next = index + 1;
            if (next >= rows.length ||
                rows[next].unit != unit ||
                rows[next].line != line) {
              break;
            }
            index = next;
          }
        }
        return (block, index);
      }
    }
    final index = anchor.beforeUnits
        ? anchor.fromTop
        : rows.length - 1 - anchor.fromBottom;
    return (block, index.clamp(0, rows.length - 1));
  }

  /// Drops the cached rows of blocks and units that are gone.
  void _prune(List<Block> all) {
    final live = {for (final b in all) b.key};
    _blockRows.removeWhere((key, _) => !live.contains(key));
    _cardRows.removeWhere((key, _) => !live.contains(key));
    final handles = {for (final b in all) ?b.card?.handle};
    _unitRows.removeWhere((key, _) => !handles.contains(key.handle));
    // A unit the loader evicted keeps no measured rows, and its card's
    // height is measured again when it is next laid out.
    final evicted = {
      for (final MapEntry(:key, :value) in _unitRows.entries)
        if (value.measured && (loader.shown(key)?.lines.isEmpty ?? true)) key,
    };
    if (evicted.isEmpty) return;
    _unitRows.removeWhere((key, _) => evicted.contains(key));
    final stale = {for (final key in evicted) key.handle};
    for (final block in all) {
      if (stale.contains(block.card?.handle)) _cardRows.remove(block.key);
    }
  }

  List<TranscriptRow> _card(Block block, CardFacts card, int width) {
    final handle = card.handle;
    final units = handle == null || card.running
        ? const <UnitKey>[]
        : folded
        ? [UnitKey.tail(handle)]
        : [for (var p = 1; p <= _pagesOf(handle); p++) UnitKey.page(handle, p)];
    final unitRows = [for (final key in units) _unit(key, width)];
    final signature = _CardSignature((block, width, unitRows));
    final cached = _cardRows[block.key];
    if (cached != null && cached.signature == signature) return cached.rows;
    final rows = <TranscriptRow>[
      for (final row in wrapRow([
        ...safeRow(card.tool),
        if (card.argument.isNotEmpty) const SafeRun(' '),
        ...safeRow(card.argument),
      ], width))
        TranscriptRow(row),
    ];
    final starts = <UnitKey, int>{};
    for (var i = 0; i < units.length; i++) {
      starts[units[i]] = rows.length;
      rows.addAll(unitRows[i]);
    }
    final foot = [
      card.label,
      ?card.summary,
      if (card.status == 'failed') ?card.reason,
      if (card.elapsed case final elapsed?) _seconds(elapsed),
    ].join(' · ');
    for (final row in wrapRow(safeRow(foot), width)) {
      rows.add(TranscriptRow(row));
    }
    _cardRows[block.key] = _Cached(signature, rows, starts: starts);
    return rows;
  }

  int _pagesOf(String handle) {
    final total = loader.totalOf(handle);
    return total == null
        ? 1
        : math.max(1, (total + pageLines - 1) ~/ pageLines);
  }

  /// The rows of one unit, cached while what the loader holds for it and
  /// the width stay the same.
  List<TranscriptRow> _unit(UnitKey key, int width) {
    final shown = loader.shown(key);
    final total = loader.totalOf(key.handle);
    final signature = (width, total, _signatureOf(shown));
    final cached = _unitRows[key];
    if (cached != null && cached.signature == signature) return cached.rows;
    final rows = key.isTail
        ? _tail(key, shown, width)
        : _page(key, shown, total, width);
    final measured = shown != null && shown.lines.isNotEmpty;
    _unitRows[key] = _Cached(signature, rows, measured: measured);
    return rows;
  }

  /// A folded card's body: the hint, the held tail lines and its markers.
  List<TranscriptRow> _tail(UnitKey key, UnitShown? shown, int width) {
    if (shown == null) {
      return [
        TranscriptRow(const [SafeRun(loadingText)], unit: key),
      ];
    }
    final rows = <TranscriptRow>[];
    final start = shown.start;
    if (start != null && start > 1) {
      rows.add(TranscriptRow([SafeRun(hiddenLinesText(start - 1))], unit: key));
    }
    if (shown.earlierNotLoaded) {
      rows.add(TranscriptRow(const [SafeRun(earlierNotLoadedText)], unit: key));
    }
    for (final MapEntry(key: line, value: held) in shown.lines.entries) {
      rows.addAll(_line(key, line, held, width));
    }
    final last = shown.lines.keys.lastOrNull;
    if (shown.notLoaded) {
      rows.add(
        TranscriptRow(const [SafeRun(notLoadedText)], unit: key, line: last),
      );
    }
    if (shown.failure case final reason?) {
      rows.add(
        TranscriptRow(
          [SafeRun(unavailableText(reason))],
          unit: key,
          line: last,
        ),
      );
    }
    if (rows.isEmpty) {
      rows.add(TranscriptRow(const [SafeRun(loadingText)], unit: key));
    }
    return rows;
  }

  /// An unfolded card's page: every line of it, held, or one row saying
  /// why it is not; a page not loaded keeps only its line count.
  List<TranscriptRow> _page(
    UnitKey key,
    UnitShown? shown,
    int? total,
    int width,
  ) {
    final first = (key.page - 1) * pageLines + 1;
    final last = total == null ? first : math.min(total, first + pageLines - 1);
    final rows = <TranscriptRow>[];
    final failed = shown?.failure;
    var failureShown = false;
    for (var line = first; line <= last; line++) {
      final held = shown?.lines[line];
      if (held != null) {
        rows.addAll(_line(key, line, held, width));
        continue;
      }
      final start = shown?.start;
      final String text;
      if (start != null && line < start) {
        text = earlierNotLoadedText;
      } else if (failed != null) {
        if (failureShown) continue;
        failureShown = true;
        text = unavailableText(failed);
      } else if (shown?.notLoaded ?? false) {
        text = notLoadedText;
      } else {
        text = loadingText;
      }
      rows.add(TranscriptRow([SafeRun(text)], unit: key, line: line));
    }
    return rows;
  }

  List<TranscriptRow> _line(UnitKey key, int line, HeldLine held, int width) =>
      [
        for (final row in safeRows(held.text, SafeKind.multiLine, width))
          TranscriptRow(row, unit: key, line: line),
        if (held.cut)
          TranscriptRow(const [SafeRun(lineCutRow)], unit: key, line: line),
      ];

  static List<TranscriptRow> _plain(String text, int width) => [
    if (text.isNotEmpty)
      for (final row in wrapRow(safeRow(text), width)) TranscriptRow(row),
  ];
}

String _seconds(Duration elapsed) =>
    '${(elapsed.inMilliseconds / 1000).toStringAsFixed(1)}s';

/// What decides a unit's rows: the held range and its markers. A unit's
/// held lines only change by adding or trimming at its ends, so the count
/// and both ends name them.
typedef _Signature = (int, int?, int?, int?, bool, bool, String?);

_Signature? _signatureOf(UnitShown? shown) => shown == null
    ? null
    : (
        shown.lines.length,
        shown.lines.keys.firstOrNull,
        shown.lines.keys.lastOrNull,
        shown.start,
        shown.earlierNotLoaded,
        shown.notLoaded,
        shown.failure,
      );

/// A card's signature: its block, the width and its units' row lists,
/// compared by identity, since a unit's rows are rebuilt when they change.
final class _CardSignature {
  _CardSignature(this.key);

  final (Block, int, List<List<TranscriptRow>>) key;

  @override
  bool operator ==(Object other) {
    if (other is! _CardSignature) return false;
    final (block, width, units) = key;
    final (otherBlock, otherWidth, otherUnits) = other.key;
    if (block != otherBlock || width != otherWidth) return false;
    if (units.length != otherUnits.length) return false;
    for (var i = 0; i < units.length; i++) {
      if (!identical(units[i], otherUnits[i])) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(key.$1, key.$2, units.length);

  List<List<TranscriptRow>> get units => key.$3;
}

/// A row by its block and what it shows.
typedef _Position = (int, int);

/// The top visible row while scrolled up: its block, and its unit, line
/// and row within the line when it shows output, else its place from the
/// block's top or bottom.
final class _Anchor {
  const _Anchor(
    this.block, {
    required this.unit,
    required this.line,
    required this.sub,
    required this.fromTop,
    required this.fromBottom,
    required this.beforeUnits,
  });

  final String block;
  final UnitKey? unit;
  final int? line;
  final int sub;
  final int fromTop;
  final int fromBottom;
  final bool beforeUnits;
}

final class _Cached {
  const _Cached(
    this.signature,
    this.rows, {
    this.measured = false,
    this.starts = const {},
  });

  final Object signature;
  final List<TranscriptRow> rows;

  /// A card's units by the row they start at.
  final Map<UnitKey, int> starts;

  /// Whether the rows come from held lines.
  final bool measured;
}
