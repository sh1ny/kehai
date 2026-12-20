/// The transcript (design D6): blocks built from the tree mirror and the
/// stream, their wrapped rows cached per block and width, and the window
/// of rows the screen shows.
///
/// Only the rows near the window are built: the window walks the blocks
/// from the end and stops one window above the visible rows. Card output
/// comes from the [ResultLoader]; the window names the units it shows and
/// the ones one window above and below, which become the loader's view.
library;

import 'dart:collection';
import 'dart:math' as math;

import '../../client/mirror.dart';
import '../../client/render.dart' show argumentText;
import '../safe_text.dart';
import 'result_loader.dart';
import 'status_line.dart' show usageFooter;

/// The row under an unfolded card's line that is not loaded yet.
const loadingText = 'loading…';

/// The row under a line the engine cut.
const lineCutRow = lineCutText;

/// The folded card's hint for [hidden] lines before the first shown.
String hiddenLinesText(int hidden) => '+$hidden lines (Ctrl+O)';

/// The row shown when a unit's read failed with [reason].
String unavailableText(String reason) => 'output unavailable: $reason';

/// The UTF-8 bytes of text a frame wraps for its visible rows, and the
/// bytes a frame's background rewrap takes (design D5).
const frameBytes = 256 * 1024;

/// The blocks a frame's background rewrap visits.
const frameBlocks = 4096;

/// A row not wrapped yet.
const pendingRowText = '…';

/// The marker under the window while scrolled up, for [n] rows below.
String linesBelowText(int n) => n == 1 ? '1 line below' : '$n lines below';

/// What one frame wrapped.
final class FrameWork {
  /// The bytes wrapped for visible rows.
  int visibleBytes = 0;

  /// The bytes the background rewrap wrapped.
  int backgroundBytes = 0;

  /// The blocks the background rewrap visited.
  int backgroundBlocks = 0;

  /// Each wrapping slice: the block and the UTF-16 offsets it went from
  /// and to.
  final slices = <(String, int, int)>[];
}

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

  /// A settled exchange's usage footer.
  footer,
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
/// gives the time the client saw each call take, by call key, and
/// [exchangeElapsed] each exchange's, by exchange key. A settled exchange
/// ends with its usage footer.
List<Block> blocksOf(
  TreeMirror mirror, {
  Map<int, String> streams = const {},
  Map<String, Duration> elapsed = const {},
  Map<String, Duration> exchangeElapsed = const {},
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
    final keys = stepsOf[key] ?? const <String>[];
    for (final stepKey in keys) {
      blocks.addAll(
        _stepBlocks(stepKey, _map(steps[stepKey]), calls, streams, elapsed),
      );
    }
    final state = node['state'];
    if (keys.isNotEmpty && state is String && state != 'running') {
      blocks.add(
        Block(
          key: 'body/exchanges/$key/footer',
          kind: BlockKind.footer,
          title: '',
          text: usageFooter([
            for (final stepKey in keys) _map(steps[stepKey]),
          ], elapsed: exchangeElapsed[key]),
          active: false,
        ),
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
  const TranscriptRow(
    this.runs, {
    this.unit,
    this.line,
    this.offset,
    this.pending = false,
  });

  final List<SafeRun> runs;

  /// Where in a text block's text the row starts, or null.
  final int? offset;

  /// Whether the row stands for text not wrapped yet.
  final bool pending;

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
    this.marker,
    this.topBlock,
    this.positions = const [],
  });

  /// Each visible row's block index and its row index in that block.
  final List<(int, int)> positions;

  /// The key of the block holding the top row, or null when empty.
  final String? topBlock;

  /// The `N lines below` marker while scrolled up, else null.
  final String? marker;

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

  final Map<String, _TextWrap> _texts = {};
  final Map<UnitKey, _Cached> _unitRows = {};
  final Map<String, _Cached> _cardRows = {};

  /// The last window laid out, or null.
  TranscriptWindow? lastWindow;

  /// What the current frame wrapped.
  FrameWork work = FrameWork();

  int _visibleLeft = frameBytes;

  /// The rewrap pass after a width change: it visits every block once,
  /// from the top visible block forward and round.
  _Rewrap? _rewrap;

  /// Text blocks whose rows are not all wrapped, in the order they were
  /// seen.
  final _dirty = <String>{};

  List<Block>? _pruned;

  /// The blocks, built again after [invalidate].
  List<Block> get blocks => _blocks ??= _source();

  /// Starts a frame: its visible wrapping budget is full again.
  void beginFrame() {
    _visibleLeft = frameBytes;
    work = FrameWork();
    _touched.clear();
  }

  /// Blocks the visible wrap worked on this frame: the background leaves
  /// them to the next frame, so no frame wraps more than [frameBytes] of
  /// one block.
  final _touched = <String>{};

  /// Ends a frame: layouts until the next [beginFrame] wrap nothing.
  void endFrame() => _visibleLeft = 0;

  /// Whether text is still to be wrapped at the current width.
  bool get rewrapping =>
      _rewrap != null ||
      _dirty.isNotEmpty ||
      (lastWindow?.rows.any((r) => r.pending) ?? false);

  /// The widths text rows are cached for.
  Set<int> get cachedWidths => {for (final w in _texts.values) w.width};

  /// The tree or the stream changed: the blocks are built again.
  void invalidate() => _blocks = null;

  /// Whether the window follows the end.
  bool get following => _anchor == null;

  /// The rows the window shows: one fewer while scrolled up, for the
  /// marker.
  int get _shown => following ? _height : math.max(1, _height - 1);

  /// Scrolls [rows] up (positive) or down (negative). Reaching the end
  /// follows it again.
  void scrollBy(int rows) => _inPass(() {
    final all = blocks;
    final top = _top(all);
    if (top == null || rows == 0) return;
    // Leaving the end gives a row to the marker, so the bottom row moves
    // up by [rows].
    final moved = rows > 0
        ? _up(all, top, following ? rows - 1 : rows)
        : _down(all, top, -rows);
    _anchor = _countFrom(all, moved, _height) < _height
        ? null
        : _anchorAt(all, moved);
  });

  /// Scrolls so that [offset] of [key]'s searched text is at the top: the
  /// row holding it for a text block, the block's first row otherwise.
  void reveal(String key, int offset) {
    final block = blocks.where((b) => b.key == key).firstOrNull;
    if (block == null) return;
    final text = block.card == null;
    _anchor = _Anchor(
      key,
      unit: null,
      line: null,
      sub: 0,
      offset: text ? offset : null,
      fromTop: 0,
      fromBottom: 0,
      beforeUnits: true,
    );
  }

  /// The scroll position, to restore later.
  ScrollMark saveScroll() {
    final anchor = _anchor;
    return ScrollMark._(
      anchor,
      anchor == null ? -1 : blocks.indexWhere((b) => b.key == anchor.block),
    );
  }

  /// Restores [mark]; when its block is gone, the nearest block that
  /// remains is at the top.
  void restoreScroll(ScrollMark mark) {
    final anchor = mark._anchor;
    if (anchor == null) {
      _anchor = null;
      return;
    }
    final all = blocks;
    if (all.any((b) => b.key == anchor.block)) {
      _anchor = anchor;
      return;
    }
    if (all.isEmpty) {
      _anchor = null;
      return;
    }
    final nearest = all[math.min(math.max(0, mark._index), all.length - 1)];
    _anchor = _Anchor(
      nearest.key,
      unit: null,
      line: null,
      sub: 0,
      offset: null,
      fromTop: 0,
      fromBottom: 0,
      beforeUnits: true,
    );
  }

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
    if (width != _width) {
      return [
        ..._plain(block.title, width),
        for (final row in safeRows(block.text, SafeKind.multiLine, width))
          TranscriptRow(row),
      ];
    }
    return _wrapOf(block).rows;
  }

  /// The wrapping state of text block [block] at the current width. Text
  /// that grew keeps what was wrapped; other changes start again.
  _TextWrap _wrapOf(Block block) {
    final wrap = _texts[block.key];
    if (wrap != null && wrap.width == _width) {
      if (identical(wrap.block, block) || wrap.block == block) return wrap;
      if (wrap.block.title == block.title) {
        if (wrap.text == block.text) {
          wrap.block = block;
          return wrap;
        }
        if (block.text.startsWith(wrap.text) && wrap.extend(block)) {
          _dirty.add(block.key);
          return wrap;
        }
      }
    }
    final fresh = _TextWrap(block, _width, _plain(block.title, _width));
    _texts[block.key] = fresh;
    if (!fresh.done) _dirty.add(block.key);
    return fresh;
  }

  /// Wraps the rows of text block [index] up to row [row] with the frame's
  /// visible budget, from where the wrap or the anchor's wrap stands.
  void _wrapTo(List<Block> all, int index, int row) {
    final block = all[index];
    if (block.card != null) return;
    final wrap = _wrapOf(block);
    for (var guard = 0; guard < 64 && _visibleLeft > 0; guard++) {
      if (wrap.done) return;
      final rows = wrap.rows;
      final target = math.min(row, rows.length - 1);
      if (target >= 0 && !rows[target].pending) return;
      final (cursor, until) = wrap.cursorFor(target);
      final from = cursor.offset;
      final used = cursor.advance(_visibleLeft, untilRows: until);
      _touched.add(block.key);
      _visibleLeft -= used;
      work.visibleBytes += used;
      wrap.changed();
      _pass?.remove(block.key);
      if (cursor.offset != from) {
        work.slices.add((block.key, from, cursor.offset));
      }
      if (used == 0) return;
    }
  }

  /// Wraps whole text blocks from the end up while the window is not
  /// full: the window follows the end.
  void _fillEnd(List<Block> all) {
    var left = _height;
    for (var b = all.length - 1; b >= 0 && left > 0; b--) {
      final block = all[b];
      if (block.card == null && _visibleLeft > 0) {
        final wrap = _wrapOf(block);
        if (!wrap.done) {
          final from = wrap.full.offset;
          final used = wrap.full.advance(_visibleLeft);
          _touched.add(block.key);
          _visibleLeft -= used;
          work.visibleBytes += used;
          wrap.changed();
          _pass?.remove(block.key);
          if (wrap.full.offset != from) {
            work.slices.add((block.key, from, wrap.full.offset));
          }
        }
      }
      left -= rowsOf(block, _width).length;
    }
  }

  /// Wraps the visible rows from [top] down.
  void _fillFrom(List<Block> all, _Position top) {
    var (block, row) = top;
    var left = _shown;
    while (left > 0 && block < all.length && _visibleLeft > 0) {
      _wrapTo(all, block, row + left - 1);
      left -= rowsOf(all[block], _width).length - row;
      block++;
      row = 0;
    }
  }

  /// One frame's background rewrap: at most [frameBytes] of text and
  /// [frameBlocks] blocks, the rewrap pass first, then text that changed.
  void background() {
    final all = blocks;
    var left = frameBytes;
    var visits = 0;
    Map<String, Block>? byKey;
    while (visits < frameBlocks && left > 0) {
      Block? block;
      final pass = _rewrap;
      if (pass != null) {
        while (pass.step < pass.total && block == null) {
          if (pass.total != all.length) {
            pass.total = math.min(pass.total, all.length);
            if (pass.step >= pass.total) break;
          }
          final candidate = all[(pass.start + pass.step) % pass.total];
          final wrap = _texts[candidate.key];
          if (candidate.card != null ||
              (wrap != null && wrap.width == _width && wrap.done)) {
            pass.step++;
          } else if (_touched.contains(candidate.key)) {
            // Left for the changed-text work of a later frame.
            _dirty.add(candidate.key);
            pass.step++;
          } else {
            block = candidate;
          }
        }
        if (block == null) _rewrap = null;
      }
      if (block == null) {
        final gone = <String>[];
        for (final key in _dirty) {
          if (_touched.contains(key)) continue;
          byKey ??= {for (final b in all) b.key: b};
          final candidate = byKey[key];
          final wrap = _texts[key];
          if (candidate == null ||
              candidate.card != null ||
              (wrap != null && wrap.width == _width && wrap.done)) {
            gone.add(key);
          } else {
            block = candidate;
            break;
          }
        }
        _dirty.removeAll(gone);
      }
      if (block == null) break;
      visits++;
      final wrap = _wrapOf(block);
      final from = wrap.full.offset;
      final used = wrap.full.advance(left);
      left -= used;
      work.backgroundBytes += used;
      wrap.changed();
      _pass?.remove(block.key);
      work.slices.add((block.key, from, wrap.full.offset));
      if (!wrap.done) break;
      wrap.anchor = null;
      _dirty.remove(block.key);
      if (_rewrap case final pass?) pass.step++;
    }
    work.backgroundBlocks = visits;
  }

  /// The window of [height] rows at [width]: the rows from the top row
  /// down, and the units within one window above and below them. Only the
  /// blocks near the window are laid out.
  TranscriptWindow window(int width, int height) {
    if (width != _width) _rewidth(width);
    return _inPass(() => _window(width, height));
  }

  /// The width changed: rows wrapped for the old width are dropped, and a
  /// rewrap pass starts at the top visible block.
  void _rewidth(int width) {
    final all = blocks;
    var start = all.isEmpty ? 0 : all.length - 1;
    final anchor = _anchor;
    if (anchor != null) {
      final i = all.indexWhere((b) => b.key == anchor.block);
      if (i >= 0) start = i;
    }
    _width = width;
    _texts.clear();
    _dirty.clear();
    _rewrap = all.isEmpty ? null : _Rewrap(start, all.length);
  }

  TranscriptWindow _window(int width, int height) {
    _height = math.max(1, height);
    final all = blocks;
    _prune(all);
    if (_anchor == null) _fillEnd(all);
    var top = _top(all);
    if (top != null && _anchor != null) {
      _fillFrom(all, top);
      top = _top(all);
    }
    if (top != null &&
        _anchor != null &&
        _countFrom(all, top, _height) < _height) {
      _anchor = null;
      _fillEnd(all);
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
    final top0 = top;
    final shown = _shown;
    final visibleRows = _collect(all, top0, shown);
    final bottom = _down(all, top0, visibleRows.length - 1);
    final aboveRows = _collect(all, _up(all, top0, shown), shown)
      ..length = math.min(shown, _distance(all, _up(all, top0, shown), top0));
    final belowRows = _countFrom(all, bottom, 2) < 2
        ? const <TranscriptRow>[]
        : _collect(all, _down(all, bottom, 1), shown);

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
    final below = _heightAfter(all, bottom);
    return lastWindow = TranscriptWindow(
      rows: visibleRows,
      width: width,
      visible: [
        for (final MapEntry(:key, :value) in firstVisible.entries)
          ViewUnit(key, firstVisible: key.isTail ? null : value),
      ],
      nearby: nearby.toList(),
      above: _heightBefore(all, top0.$1) + top0.$2,
      below: below,
      marker: following ? null : linesBelowText(below),
      topBlock: all[top0.$1].key,
      positions: _positionsFrom(all, top0, visibleRows.length),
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
    return _up(all, last, _shown - 1);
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

  /// The positions of up to [limit] rows from [position] down.
  List<(int, int)> _positionsFrom(
    List<Block> all,
    _Position position,
    int limit,
  ) {
    final out = <(int, int)>[];
    var (block, row) = position;
    while (out.length < limit && block < all.length) {
      final length = rowsOf(all[block], _width).length;
      for (var r = row; r < length && out.length < limit; r++) {
        out.add((block, r));
      }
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
    final wrap = _texts[block.key];
    if (wrap != null && wrap.width == _width) return wrap.rows.length;
    return (block.title.isEmpty ? 0 : 1) + _estimate(block.text.length);
  }

  int _estimate(int units) =>
      units <= 0 ? 1 : math.max(1, (units + _width - 1) ~/ _width);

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
      offset: row.offset,
      fromTop: index,
      fromBottom: rows.length - 1 - index,
      beforeUnits: firstUnit < 0 || index < firstUnit,
    );
  }

  /// The anchor's row now, or null when its block is gone.
  _Position? _find(List<Block> all, _Anchor anchor) {
    final block = all.indexWhere((b) => b.key == anchor.block);
    if (block < 0) return null;
    final offset = anchor.offset;
    if (offset != null && all[block].card == null) {
      final index = _wrapOf(all[block]).indexOf(offset);
      _pass?.remove(anchor.block);
      return (block, index);
    }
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
    if (!identical(all, _pruned)) {
      _pruned = all;
      final live = {for (final b in all) b.key};
      _texts.removeWhere((key, _) => !live.contains(key));
      _cardRows.removeWhere((key, _) => !live.contains(key));
    }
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
      for (final row in wrapRow(safeRow(cardHead(card)), width))
        TranscriptRow(row),
    ];
    final starts = <UnitKey, int>{};
    for (var i = 0; i < units.length; i++) {
      starts[units[i]] = rows.length;
      rows.addAll(unitRows[i]);
    }
    for (final row in wrapRow(safeRow(cardFoot(card)), width)) {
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

/// A card's first row: the tool, then its argument.
String cardHead(CardFacts card) =>
    card.argument.isEmpty ? card.tool : '${card.tool} ${card.argument}';

/// A card's foot: its status, summary, failure and time.
String cardFoot(CardFacts card) => [
  card.label,
  ?card.summary,
  if (card.status == 'failed') ?card.reason,
  if (card.elapsed case final elapsed?) _seconds(elapsed),
].join(' · ');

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
    this.offset,
    required this.fromTop,
    required this.fromBottom,
    required this.beforeUnits,
  });

  final String block;
  final UnitKey? unit;
  final int? line;
  final int sub;

  /// For a text row, where in the block's text the row starts.
  final int? offset;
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

/// A saved scroll position: the anchor and its block's place.
final class ScrollMark {
  ScrollMark._(this._anchor, this._index);

  final _Anchor? _anchor;
  final int _index;
}

/// The rewrap pass over every block after a width change.
final class _Rewrap {
  _Rewrap(this.start, this.total);

  final int start;
  int total;
  int step = 0;
}

/// A text block's rows at one width: the wrap from the block's start, and
/// while that has not reached the anchor, a wrap from the anchor's offset.
/// Rows neither has reached are estimated from the text's length and drawn
/// as [pendingRowText].
final class _TextWrap {
  _TextWrap(this.block, this.width, this.title)
    : full = WrapCursor(block.text, width);

  Block block;
  final int width;
  final List<TranscriptRow> title;
  final WrapCursor full;
  WrapCursor? anchor;

  final _fullRows = <TranscriptRow>[];
  final _anchorRows = <TranscriptRow>[];
  List<TranscriptRow>? _rows;

  String get text => full.text;

  bool get done => full.done;

  /// The block's text grew; false when it must be wrapped again.
  bool extend(Block grown) {
    if (!full.extend(grown.text)) return false;
    if (anchor case final a? when !a.extend(grown.text)) anchor = null;
    block = grown;
    _rows = null;
    return true;
  }

  void changed() => _rows = null;

  List<TranscriptRow> get rows => _rows ??= _build();

  static void _sync(WrapCursor cursor, List<TranscriptRow> into) {
    for (var i = into.length; i < cursor.rows.length; i++) {
      final row = cursor.rows[i];
      into.add(TranscriptRow(row.runs, offset: row.start));
    }
  }

  TranscriptRow _tailOf(WrapCursor cursor) {
    final tail = cursor.tail;
    return TranscriptRow(tail.runs, offset: tail.start);
  }

  /// The rows the text from [from] to [to] is expected to take: each line
  /// at least one row, longer ones one row per [width] code units.
  int _estimate(int from, int to) {
    if (to <= from) return 0;
    var rows = 0;
    var start = from;
    while (start < to) {
      var end = text.indexOf('\n', start);
      if (end < 0 || end >= to) end = to;
      rows += math.max(1, (end - start + width - 1) ~/ width);
      start = end + 1;
    }
    return rows;
  }

  List<TranscriptRow> _build() {
    _sync(full, _fullRows);
    if (full.done) {
      anchor = null;
      return [...title, ..._fullRows, _tailOf(full)];
    }
    final parts = <Object>[title, _fullRows];
    final a = anchor;
    final end = text.length;
    if (a != null && a.begin >= full.tailStart) {
      _sync(a, _anchorRows);
      parts.add(
        _Pending(
          text,
          full.tailStart,
          a.begin,
          _estimate(full.tailStart, a.begin),
        ),
      );
      parts.add(_anchorRows);
      if (a.done) {
        parts.add([_tailOf(a)]);
      } else {
        parts.add(
          _Pending(
            text,
            a.tailStart,
            end,
            math.max(1, _estimate(a.tailStart, end)),
          ),
        );
      }
    } else {
      if (a != null) {
        anchor = null;
        _anchorRows.clear();
      }
      parts.add(
        _Pending(
          text,
          full.tailStart,
          end,
          math.max(1, _estimate(full.tailStart, end)),
        ),
      );
    }
    return _Rows(parts);
  }

  /// The cursor that wraps row [index], and the rows it must hold for it.
  (WrapCursor, int) cursorFor(int index) {
    final a = anchor;
    final fullEnd = title.length + _fullRows.length;
    if (a != null && a.begin >= full.tailStart) {
      final anchorStart = fullEnd + _estimate(full.tailStart, a.begin);
      if (index >= anchorStart) return (a, index - anchorStart + 1);
    }
    return (full, math.max(1, index - title.length + 1));
  }

  /// The row that holds [offset] of the text. Past the wrapped rows, a
  /// wrap starts at [offset] so the row there begins it.
  int indexOf(int offset) {
    _sync(full, _fullRows);
    if (full.done || offset < full.tailStart) {
      final rows = full.done ? [..._fullRows, _tailOf(full)] : _fullRows;
      return title.length + _last(rows, offset);
    }
    final fullEnd = title.length + _fullRows.length;
    var a = anchor;
    if (a != null && a.begin >= full.tailStart && offset >= a.begin) {
      _sync(a, _anchorRows);
      final rows = a.done ? [..._anchorRows, _tailOf(a)] : _anchorRows;
      if (a.done || (rows.isNotEmpty && offset < a.tailStart)) {
        return fullEnd +
            _estimate(full.tailStart, a.begin) +
            _last(rows, offset);
      }
    }
    var start = math.min(offset, text.length);
    if (start > 0 && start < text.length) {
      final c = text.codeUnitAt(start);
      if (c >= 0xdc00 && c <= 0xdfff) start++;
    }
    a = anchor = WrapCursor(text, width, start: start);
    _anchorRows.clear();
    _rows = null;
    return fullEnd + _estimate(full.tailStart, a.begin);
  }

  /// The last of [rows] starting at or before [offset].
  static int _last(List<TranscriptRow> rows, int offset) {
    var lo = 0;
    var hi = rows.length - 1;
    var found = 0;
    while (lo <= hi) {
      final mid = (lo + hi) >> 1;
      if ((rows[mid].offset ?? 0) <= offset) {
        found = mid;
        lo = mid + 1;
      } else {
        hi = mid - 1;
      }
    }
    return found;
  }
}

/// Rows of text not wrapped yet, [count] of them standing for the text
/// from [from] to [to].
final class _Pending {
  _Pending(this.text, this.from, this.to, this.count);

  final String text;
  final int from;
  final int to;
  final int count;

  TranscriptRow row(int i) {
    var at = count <= 1 ? from : from + (to - from) * i ~/ count;
    if (at > 0 && at < text.length) {
      final c = text.codeUnitAt(at);
      if (c >= 0xdc00 && c <= 0xdfff) at++;
    }
    return TranscriptRow(
      const [SafeRun(pendingRowText)],
      offset: at,
      pending: true,
    );
  }
}

/// A block's rows made of wrapped rows and [_Pending] runs.
final class _Rows extends ListBase<TranscriptRow> {
  _Rows(this._parts) {
    var end = 0;
    for (final part in _parts) {
      end += part is _Pending ? part.count : (part as List).length;
      _ends.add(end);
    }
  }

  final List<Object> _parts;
  final _ends = <int>[];

  @override
  int get length => _ends.isEmpty ? 0 : _ends.last;

  @override
  set length(int value) => throw UnsupportedError('rows are read-only');

  @override
  TranscriptRow operator [](int index) {
    RangeError.checkValidIndex(index, this);
    var start = 0;
    for (var i = 0; i < _parts.length; i++) {
      if (index < _ends[i]) {
        final part = _parts[i];
        return part is _Pending
            ? part.row(index - start)
            : (part as List<TranscriptRow>)[index - start];
      }
      start = _ends[i];
    }
    throw RangeError.index(index, this);
  }

  @override
  void operator []=(int index, TranscriptRow value) =>
      throw UnsupportedError('rows are read-only');
}
