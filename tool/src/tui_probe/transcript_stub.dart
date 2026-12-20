/// The lazy-list transcript stub that gate G4 measures (D6): blocks in
/// nocterm's lazy `ListView.builder`, wrapped lines cached per block and
/// width, wrapping and search done in slices of bounded text (D5), and a
/// long block painting only its visible rows.
library;

import 'dart:math' as math;

import 'package:nocterm/nocterm.dart';

/// Text one slice handles: 256 KiB (D5). Counted in UTF-16 code units
/// here, which bounds the bytes within a factor of 1.5.
const sliceUnits = 256 * 1024;

/// The most blocks a sliced pass visits per frame (D5).
const blocksPerFrame = 4096;

/// A grapheme cluster holds at most this many code points (D5).
const clusterCap = 32;

/// The work budget of the frame being drawn, shared by every block.
final class FrameBudget {
  var units = sliceUnits;

  void reset() => units = sliceUnits;
}

/// A transcript block. Lines are only appended; any other change bumps
/// [revision] and drops the wrap cache.
final class Block {
  Block(this.lines, {this.card = false});

  final List<String> lines;
  final bool card;
  var folded = true;
  var revision = 0;
  WrapCache? _wrap;

  /// The render object showing this block, when it is built: a change
  /// marks only it dirty (D6).
  RenderObject? _shownBy;

  /// This block's wrap cache at [width], advanced within [budget].
  WrapCache wrapAt(int width, FrameBudget budget) {
    var wrap = _wrap;
    if (wrap == null || wrap.width != width) {
      wrap = _wrap = WrapCache(width, revision);
    }
    wrap.revision = revision;
    wrap.advance(this, budget, 1 << 40);
    return wrap;
  }

  /// Rows at the width of the last wrap: wrapped rows plus an estimate
  /// from the character count for the rest.
  int heightOf(WrapCache wrap) => wrap.done(this)
      ? wrap.rows.length
      : wrap.rows.length + (wrap.remaining(this) / wrap.width).ceil() + 1;

  void append(String line) {
    lines.add(line);
    revision++;
    _shownBy?.markNeedsLayout();
  }

  void setFolded(bool value) {
    if (folded == value) return;
    folded = value;
    revision++;
    _wrap = null;
    _shownBy?.markNeedsLayout();
  }

  /// The lines shown: a folded card shows its last four and a footer.
  List<String> get shown => card && folded && lines.length > 4
      ? [
          ...lines.sublist(lines.length - 4),
          '+${lines.length - 4} lines (Ctrl+O)',
        ]
      : lines;

  int get length => lines.fold(0, (n, l) => n + l.length);
}

bool _combining(int c) =>
    (c >= 0x300 && c <= 0x36f) ||
    (c >= 0x1ab0 && c <= 0x1aff) ||
    (c >= 0x1dc0 && c <= 0x1dff) ||
    (c >= 0x20d0 && c <= 0x20ff) ||
    (c >= 0xfe20 && c <= 0xfe2f) ||
    c == 0x200d ||
    (c >= 0xfe00 && c <= 0xfe0f);

bool _wide(int c) =>
    (c >= 0x1100 && c <= 0x115f) ||
    (c >= 0x2e80 && c <= 0xa4cf) ||
    (c >= 0xac00 && c <= 0xd7a3) ||
    (c >= 0xf900 && c <= 0xfaff) ||
    (c >= 0xfe30 && c <= 0xfe4f) ||
    (c >= 0xff00 && c <= 0xff60) ||
    (c >= 0xffe0 && c <= 0xffe6) ||
    (c >= 0x1f300 && c <= 0x1faff) ||
    (c >= 0x20000 && c <= 0x3fffd);

/// Marker drawn for a zero-width code point past the cluster cap.
const capMarker = '\u00b7';

/// Wrapped rows of one block at one width, built in resumable slices: a
/// slice may stop inside a line and carries its column and the cluster it
/// stopped before, so slicing never changes the wrapping.
final class WrapCache {
  WrapCache(this.width, this.revision);

  final int width;
  int revision;
  final rows = <String>[];
  var _line = 0;
  var _offset = 0;
  final _row = StringBuffer();
  var _column = 0;
  var _clusterPoints = 0;

  bool done(Block block) => _line >= block.shown.length;

  /// Remaining text, for the height estimate.
  int remaining(Block block) {
    final shown = block.shown;
    var n = 0;
    for (var i = _line; i < shown.length; i++) {
      n += shown[i].length - (i == _line ? _offset : 0);
    }
    return n;
  }

  /// Wraps forward until done, [rowsWanted] rows exist, or [budget] is
  /// spent.
  void advance(Block block, FrameBudget budget, int rowsWanted) {
    final shown = block.shown;
    while (_line < shown.length &&
        budget.units > 0 &&
        rows.length < rowsWanted) {
      final line = shown[_line];
      final end = math.min(line.length, _offset + budget.units);
      var i = _offset;
      while (i < end && rows.length < rowsWanted) {
        var c = line.codeUnitAt(i);
        var units = 1;
        if (c >= 0xd800 && c <= 0xdbff && i + 1 < line.length) {
          c =
              0x10000 +
              ((c - 0xd800) << 10) +
              (line.codeUnitAt(i + 1) - 0xdc00);
          units = 2;
        }
        if (_combining(c) &&
            _clusterPoints > 0 &&
            _clusterPoints < clusterCap) {
          _row.writeCharCode(c);
          _clusterPoints++;
        } else if (_combining(c)) {
          // Past the cap, or with no base: its own cluster, drawn as a
          // marker one column wide.
          _put(capMarker, 1);
          _clusterPoints = 0;
        } else {
          final w = c == 0x09 ? 1 : (_wide(c) ? 2 : 1);
          _put(String.fromCharCode(c), w);
          _clusterPoints = 1;
        }
        i += units;
      }
      budget.units -= i - _offset;
      _offset = i;
      if (_offset >= line.length) {
        _flush();
        _line++;
        _offset = 0;
      }
    }
  }

  void _put(String text, int w) {
    if (_column + w > width) _flush();
    _row.write(text);
    _column += w;
  }

  void _flush() {
    rows.add(_row.toString());
    _row.clear();
    _column = 0;
    _clusterPoints = 0;
  }
}

/// One block of the lazy list.
final class BlockView extends SingleChildRenderObjectComponent {
  const BlockView(this.block, this.budget, {super.key});

  final Block block;
  final FrameBudget budget;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      RenderBlock(block, budget);

  @override
  void updateRenderObject(
    BuildContext context,
    covariant RenderBlock renderObject,
  ) {
    renderObject.update(block);
  }
}

/// Render objects whose wrap is still in progress; marked for layout each
/// frame.
final pendingLayout = <RenderObject>{};

/// Lays a block out from its wrap cache and paints only its visible rows.
final class RenderBlock extends RenderObject {
  RenderBlock(this._block, this._budget) {
    _block._shownBy = this;
  }

  Block _block;
  final FrameBudget _budget;

  void update(Block block) {
    if (identical(block, _block)) return;
    if (identical(_block._shownBy, this)) _block._shownBy = null;
    _block = block.._shownBy = this;
    markNeedsLayout();
  }

  @override
  void detach() {
    if (identical(_block._shownBy, this)) _block._shownBy = null;
    pendingLayout.remove(this);
    super.detach();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _block._shownBy = this;
  }

  @override
  void performLayout() {
    final width = math.max(1, constraints.maxWidth.toInt());
    // Wrap within the frame's shared budget; the rest of the block waits
    // for later slices and shows `…` until then.
    final wrap = _block.wrapAt(width, _budget);
    if (wrap.done(_block)) {
      pendingLayout.remove(this);
    } else {
      pendingLayout.add(this);
    }
    size = constraints.constrain(
      Size(width.toDouble(), _block.heightOf(wrap).toDouble()),
    );
  }

  @override
  void paint(canvas, Offset offset) {
    super.paint(canvas, offset);
    final wrap = _block._wrap;
    if (wrap == null) return;
    final top = offset.dy.toInt();
    final first = math.max(0, -top);
    final last = math.min(
      size.height.toInt(),
      canvas.area.height.toInt() - top,
    );
    for (var r = first; r < last; r++) {
      final text = r < wrap.rows.length ? wrap.rows[r] : '…';
      canvas.drawText(Offset(offset.dx, (top + r).toDouble()), text);
    }
  }
}

/// A search with no expected match, resumed a slice per frame: at most
/// [sliceUnits] of text and [blocksPerFrame] blocks per frame (D5).
final class SearchCursor {
  SearchCursor(this.query);

  final String query;
  var block = 0;
  var line = 0;
  var offset = 0;
  var matches = 0;

  bool done(List<Block> blocks) => block >= blocks.length;

  void slice(List<Block> blocks) {
    var units = sliceUnits;
    var visited = 0;
    final overlap = query.length - 1;
    while (block < blocks.length && units > 0 && visited < blocksPerFrame) {
      final lines = blocks[block].lines;
      if (line >= lines.length) {
        block++;
        line = 0;
        offset = 0;
        visited++;
        continue;
      }
      final text = lines[line];
      final end = math.min(text.length, offset + units);
      // The slice repeats the last query length minus one units, so a
      // match across a slice boundary is found once.
      final from = math.max(0, offset - overlap);
      final chunk = text.substring(from, end);
      var at = chunk.indexOf(query);
      while (at >= 0) {
        if (from + at + query.length > offset) matches++;
        at = chunk.indexOf(query, at + 1);
      }
      units -= end - offset;
      offset = end;
      if (offset >= text.length) {
        line++;
        offset = 0;
      }
    }
  }
}

/// Where the one-pass view starts: a block and a row inside it (D5), or
/// the end of the transcript.
final class Anchor {
  var block = 0;
  var row = 0;
  var atEnd = false;
}

/// The one-pass transcript (D6 fallback): one render object for the whole
/// transcript, painting only the visible rows from the blocks' wrap
/// caches. nocterm keeps everything around it.
final class OnePassView extends SingleChildRenderObjectComponent {
  const OnePassView(
    this.blocks,
    this.anchor,
    this.budget, {
    this.created,
    super.key,
  });

  final List<Block> blocks;
  final Anchor anchor;
  final FrameBudget budget;
  final void Function(RenderTranscript)? created;

  @override
  RenderObject createRenderObject(BuildContext context) {
    final r = RenderTranscript(blocks, anchor, budget);
    created?.call(r);
    return r;
  }
}

/// The render object of [OnePassView].
final class RenderTranscript extends RenderObject {
  RenderTranscript(this._blocks, this.anchor, this._budget);

  final List<Block> _blocks;
  final Anchor anchor;
  final FrameBudget _budget;

  /// The rows drawn last frame: block index, wrap and first row.
  final _visible = <(int, WrapCache, int)>[];

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    for (final b in _blocks) {
      b._shownBy = this;
    }
  }

  @override
  void detach() {
    for (final b in _blocks) {
      if (identical(b._shownBy, this)) b._shownBy = null;
    }
    pendingLayout.remove(this);
    super.detach();
  }

  /// Moves the anchor to absolute row [row], walking block heights from
  /// the top (estimates for blocks not wrapped at this width).
  void jumpToRow(int row) {
    final width = size.width.toInt();
    var left = row;
    var b = 0;
    while (b < _blocks.length) {
      final wrap = _blocks[b]._wrap;
      final h = wrap != null && wrap.width == width
          ? _blocks[b].heightOf(wrap)
          : (_blocks[b].length / math.max(1, width)).ceil() + 1;
      if (left < h) break;
      left -= h;
      b++;
    }
    anchor
      ..atEnd = false
      ..block = math.min(b, _blocks.length - 1)
      ..row = b < _blocks.length ? left : 0;
    markNeedsLayout();
  }

  void scrollToEnd() {
    anchor.atEnd = true;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    size = constraints.constrain(
      Size(constraints.maxWidth, constraints.maxHeight),
    );
    final width = math.max(1, size.width.toInt());
    final height = size.height.toInt();
    _visible.clear();
    var pending = false;
    if (anchor.atEnd) {
      // Walk back from the last block until the window is full.
      var rows = 0;
      var b = _blocks.length - 1;
      while (b >= 0 && rows < height) {
        final wrap = _blocks[b].wrapAt(width, _budget);
        pending |= !wrap.done(_blocks[b]);
        rows += _blocks[b].heightOf(wrap);
        if (rows < height) b--;
      }
      anchor
        ..block = math.max(0, b)
        ..row = math.max(0, rows - height);
    }
    var rows = 0;
    var b = anchor.block;
    var first = anchor.row;
    while (b < _blocks.length && rows < height) {
      final wrap = _blocks[b].wrapAt(width, _budget);
      pending |= !wrap.done(_blocks[b]);
      _visible.add((b, wrap, first));
      rows += _blocks[b].heightOf(wrap) - first;
      first = 0;
      b++;
    }
    if (pending) {
      pendingLayout.add(this);
    } else {
      pendingLayout.remove(this);
    }
  }

  @override
  void paint(canvas, Offset offset) {
    super.paint(canvas, offset);
    final height = size.height.toInt();
    var y = 0;
    for (final (b, wrap, first) in _visible) {
      final h = _blocks[b].heightOf(wrap);
      for (var r = first; r < h && y < height; r++, y++) {
        final text = r < wrap.rows.length ? wrap.rows[r] : '…';
        canvas.drawText(Offset(offset.dx, offset.dy + y), text);
      }
      if (y >= height) break;
    }
  }
}
