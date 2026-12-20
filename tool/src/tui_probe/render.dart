/// `render`: the renderer workloads of gate G4 through nocterm's binding
/// with a null sink, timing layout+paint, diff and emission separately.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:kehai/src/tui/app/terminal_session.dart';
import 'package:nocterm/nocterm.dart';

import 'evidence.dart';
import 'transcript_stub.dart';

/// The declared window sizes.
const declaredSizes = {'S-A': (100, 30), 'S-B': (200, 60)};

/// Frame budgets: p95 redraw and p95 append, in microseconds.
const redrawBudgetMicros = 16000;

/// The append budget was 1 ms until the owner raised it after the first run.
const appendBudgetMicros = 1500;

/// One frame's timings, in microseconds.
final class FrameSample {
  const FrameSample(
    this.layoutPaint,
    this.diff,
    this.emission,
    this.total, [
    this.paint = 0,
  ]);

  final int layoutPaint;

  /// The paint part of [layoutPaint].
  final int paint;
  final int diff;
  final int emission;
  final int total;
}

/// The percentiles of one measured series.
Map<String, int> summarise(List<int> micros) {
  if (micros.isEmpty) return const {};
  final sorted = [...micros]..sort();
  int at(double p) =>
      sorted[math.min(sorted.length - 1, (p * sorted.length).ceil() - 1)];
  return {'p50': at(0.5), 'p95': at(0.95), 'max': sorted.last};
}

/// The transcript model the stub renderer draws.
final class Transcript extends Listenable {
  Transcript(this.blocks);

  final List<Block> blocks;

  /// `lazy-list` or `one-pass` (D6).
  var renderer = 'lazy-list';
  final controller = ScrollController();
  final anchor = Anchor();
  RenderTranscript? _onePass;
  final budget = FrameBudget();

  void jumpToRow(int row) => renderer == 'one-pass'
      ? _onePass?.jumpToRow(row)
      : controller.jumpTo(row.toDouble());

  void scrollToEnd() => renderer == 'one-pass'
      ? _onePass?.scrollToEnd()
      : controller.scrollToEnd();
  SearchCursor? search;
  var status = '';
  final _listeners = <VoidCallback>[];

  /// The status line changed. Blocks mark themselves dirty (D6): a delta
  /// never rebuilds the list.
  void statusChanged() {
    for (final l in List.of(_listeners)) {
      l();
    }
  }

  @override
  void addListener(VoidCallback listener) => _listeners.add(listener);

  @override
  void removeListener(VoidCallback listener) => _listeners.remove(listener);
}

/// The lazy-list transcript stub: built once; blocks and the status line
/// update themselves.
final class TranscriptView extends StatelessComponent {
  const TranscriptView(this.model, {super.key});

  final Transcript model;

  @override
  Component build(BuildContext context) => Column(
    children: [
      Expanded(
        child: model.renderer == 'one-pass'
            ? OnePassView(
                model.blocks,
                model.anchor,
                model.budget,
                created: (r) => model._onePass = r,
              )
            : ListView.builder(
                // nocterm builds every item unless asked to be lazy.
                lazy: true,
                controller: model.controller,
                itemCount: model.blocks.length,
                itemBuilder: (context, index) =>
                    BlockView(model.blocks[index], model.budget),
              ),
      ),
      _StatusLine(model),
    ],
  );
}

final class _StatusLine extends StatefulComponent {
  const _StatusLine(this.model);

  final Transcript model;

  @override
  State<_StatusLine> createState() => _StatusLineState();
}

final class _StatusLineState extends State<_StatusLine> {
  @override
  void initState() {
    super.initState();
    component.model.addListener(_changed);
  }

  @override
  void dispose() {
    component.model.removeListener(_changed);
    super.dispose();
  }

  void _changed() => setState(() {});

  @override
  Component build(BuildContext context) => Text(component.model.status);
}

/// A workload: its transcript and one step per frame.
final class Workload {
  Workload(this.id, this.describe, this.build, this.step, {this.frames = 100});

  final String id;
  final String describe;
  final Transcript Function() build;

  /// Mutates the model for frame [i]; returns a new window width to apply,
  /// or null.
  final int? Function(Transcript model, int i, int width) step;
  final int frames;
}

String _line(math.Random r, int i) {
  const words = [
    'reader',
    'decoder',
    'frame',
    'paste',
    'resize',
    'budget',
    'block',
    'search',
    'session',
    'engine',
    'steer',
    'queue',
    'prompt',
    'card',
  ];
  final n = 3 + r.nextInt(12);
  final text = [for (var k = 0; k < n; k++) words[r.nextInt(words.length)]]
      .join(' ');
  return '$text $i';
}

List<Block> _shortBlocks(int lines, {int seed = 1, bool cards = false}) {
  final r = math.Random(seed);
  final blocks = <Block>[];
  var made = 0;
  while (made < lines) {
    final size = cards ? 20 : 1 + r.nextInt(3);
    blocks.add(
      Block([for (var k = 0; k < size; k++) _line(r, made + k)], card: cards),
    );
    made += size;
  }
  return blocks;
}

/// A search with no match, resumed a slice per frame (D5); a finished
/// scan starts again so every frame searches.
int? _searchSlice(Transcript m, int i) {
  var search = m.search;
  if (search == null || search.done(m.blocks)) {
    search = m.search = SearchCursor('\u0007no such text\u0007');
  }
  search.slice(m.blocks);
  m.status =
      'searching block ${search.block}/${m.blocks.length} · '
      '${search.matches} matches';
  m.statusChanged();
  return null;
}

/// The workloads (a) to (j).
List<Workload> workloads() => [
  Workload(
    'a',
    'many short blocks, 5,000 lines, scrolled a page per frame',
    () => Transcript(_shortBlocks(5000)),
    (m, i, w) {
      m.jumpToRow((i * 7919) % 4000);
      return null;
    },
  ),
  Workload(
    'b',
    'one 2,000-line block streaming, the others settled (append)',
    () {
      final r = math.Random(2);
      return Transcript([
        ..._shortBlocks(3000, seed: 2),
        Block([for (var k = 0; k < 2000; k++) _line(r, k)]),
      ]);
    },
    (m, i, w) {
      m.blocks.last.append('delta $i streamed text of an assistant reply');
      m.scrollToEnd();
      return null;
    },
  ),
  Workload(
    'c',
    'folded and unfolded cards, toggled per frame',
    () => Transcript(_shortBlocks(5000, seed: 3, cards: true)),
    (m, i, w) {
      for (final b in m.blocks) {
        b.setFolded(i.isEven);
      }
      return null;
    },
  ),
  Workload(
    'd',
    'a width change per frame',
    () => Transcript(_shortBlocks(5000, seed: 4)),
    (m, i, w) => i.isEven ? w - 1 : w,
  ),
  Workload(
    'e',
    'ten width changes in a row',
    () => Transcript(_shortBlocks(5000, seed: 5)),
    (m, i, w) => w - 1 - (i % 10),
  ),
  Workload(
    'f',
    'search with no match over 5,000 lines with one 2,000-line block',
    () {
      final r = math.Random(6);
      return Transcript([
        ..._shortBlocks(3000, seed: 6),
        Block([for (var k = 0; k < 2000; k++) _line(r, k)]),
      ]);
    },
    (m, i, w) => _searchSlice(m, i),
  ),
  Workload(
    'g',
    'one block holding a single 4 MiB line, scrolled, resized and searched',
    () => Transcript([
      Block(['${'a' * (4 * 1024 * 1024 - 1)}z']),
    ]),
    (m, i, w) {
      switch (i % 3) {
        case 0:
          m.jumpToRow((i * 131) % 1000);
          return null;
        case 1:
          return i.isEven ? w - 1 : w;
        default:
          return _searchSlice(m, i);
      }
    },
    frames: 30,
  ),
  Workload(
    'h',
    'search with no match over 200,000 one-character blocks',
    () => Transcript([
      for (var k = 0; k < 200000; k++) Block(['x']),
    ]),
    (m, i, w) => _searchSlice(m, i),
  ),
  Workload(
    'i',
    'one block: a base character and 1 MiB of combining marks, '
        'scrolled and resized',
    () => Transcript([
      Block(['e${'\u0301' * (512 * 1024)}']),
    ]),
    (m, i, w) {
      if (i.isEven) {
        m.jumpToRow(i % 10);
        return null;
      }
      return (i ~/ 2).isEven ? w - 1 : w;
    },
    frames: 30,
  ),
  Workload(
    'j',
    'a width change over 200,000 one-character blocks',
    () => Transcript([
      for (var k = 0; k < 200000; k++) Block(['x']),
    ]),
    (m, i, w) => i.isEven ? w - 1 : w,
  ),
];

/// The identity of a workload's content: SHA-256 of its lines.
String workloadDigest(Transcript m) {
  final sink = _DigestSink();
  final input = sha256.startChunkedConversion(sink);
  for (final b in m.blocks) {
    for (final line in b.lines) {
      input.add(utf8.encode(line));
      input.add(const [10]);
    }
  }
  input.close();
  return '${sink.digest}';
}

final class _DigestSink implements Sink<Digest> {
  Digest? digest;

  @override
  void add(Digest data) => digest = data;

  @override
  void close() {}
}

/// Runs one workload at one size in a fresh isolate.
Future<Map<String, Object?>> measure(
  String workloadId,
  int columns,
  int rows, {
  String renderer = 'lazy-list',
  int warmup = 20,
}) => Isolate.run(() async {
  final workload = workloads().firstWhere((w) => w.id == workloadId);
  final model = workload.build()..renderer = renderer;
  final clock = FrameClock();
  var width = columns;
  final backend = KehaiBackend(
    write: (s) {
      clock.writeStarted();
      // The null sink: the frame's text is produced and dropped.
      s.length;
      clock.writeEnded();
    },
    size: () => Size(width.toDouble(), rows.toDouble()),
  );
  final binding = _MeasuringBinding(Terminal(backend), clock);
  binding.enableFrameRateLimiting = false;
  binding.initialize();
  binding.attachRootComponent(ProbeRoot(clock, TranscriptView(model)));

  Future<FrameSample> frame(int i) async {
    // A new frame: a fresh slice budget, and blocks still wrapping resume.
    model.budget.reset();
    for (final block in List.of(pendingLayout)) {
      block.markNeedsLayout();
    }
    final newWidth = workload.step(model, i, columns);
    if (newWidth != null && newWidth != width) {
      width = newWidth;
      backend.resized(Size(width.toDouble(), rows.toDouble()));
    }
    final done = clock.next = Completer<FrameSample>();
    binding.scheduleFrame();
    return done.future;
  }

  binding.drawFirstFrame();
  for (var i = 0; i < warmup; i++) {
    await frame(i);
  }
  final samples = [
    for (var i = 0; i < workload.frames; i++) await frame(warmup + i),
  ];
  binding.shutdown();
  return {
    'workload': workload.id,
    'describe': workload.describe,
    'digest': workloadDigest(model),
    'columns': columns,
    'rows': rows,
    'frames': samples.length,
    'warmup': warmup,
    'layout_paint_us': summarise([for (final s in samples) s.layoutPaint]),
    'paint_us': summarise([for (final s in samples) s.paint]),
    'diff_us': summarise([for (final s in samples) s.diff]),
    'emission_us': summarise([for (final s in samples) s.emission]),
    'total_us': summarise([for (final s in samples) s.total]),
  };
});

/// Microsecond marks of one frame, from one monotonic stopwatch: nocterm's
/// own frame timing uses the wall clock, which is too coarse on some
/// systems for a 1.5 ms budget.
final class FrameClock {
  final _watch = Stopwatch()..start();
  Completer<FrameSample>? next;
  var _start = 0;
  int? _paintStart;
  int? _paintEnd;
  int? _firstWrite;
  var _emission = 0;
  var _writeStart = 0;

  int get _now => _watch.elapsedMicroseconds;

  void frameStarted() {
    _start = _now;
    _paintStart = _paintEnd = _firstWrite = null;
    _emission = 0;
  }

  void paintStarted() => _paintStart = _now;
  void paintEnded() => _paintEnd = _now;

  void writeStarted() {
    _writeStart = _now;
    _firstWrite ??= _writeStart;
  }

  void writeEnded() => _emission += _now - _writeStart;

  void frameEnded() {
    final end = _now;
    final total = end - _start;
    // Layout+paint runs to the end of the root's paint (build included);
    // diff runs from there to the first write; emission is the time inside
    // the writes.
    final paintEnd = _paintEnd ?? end;
    final layoutPaint = paintEnd - _start;
    final diff = (_firstWrite ?? end) - paintEnd;
    final paint = paintEnd - (_paintStart ?? paintEnd);
    final c = next;
    next = null;
    c?.complete(FrameSample(layoutPaint, diff, _emission, total, paint));
  }
}

final class _MeasuringBinding extends TerminalBinding {
  _MeasuringBinding(super.terminal, this.clock);

  final FrameClock clock;

  void drawFirstFrame() => executeFrame();

  @override
  void handleDrawFrame() {
    clock.frameStarted();
    super.handleDrawFrame();
    clock.frameEnded();
  }
}

/// The root of the measured tree: marks where layout ends and paint ends.
final class ProbeRoot extends SingleChildRenderObjectComponent {
  const ProbeRoot(this.clock, Component child, {super.key})
    : super(child: child);

  final FrameClock clock;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderProbeRoot(clock);
}

final class _RenderProbeRoot extends RenderObject
    with RenderObjectWithChildMixin<RenderObject> {
  _RenderProbeRoot(this.clock);

  final FrameClock clock;

  @override
  void setupParentData(RenderObject child) {
    if (child.parentData is! BoxParentData) {
      child.parentData = BoxParentData();
    }
  }

  @override
  void performLayout() {
    final c = child;
    if (c == null) {
      size = constraints.constrain(Size.zero);
      return;
    }
    c.layout(constraints, parentUsesSize: true);
    size = c.size;
  }

  @override
  void paint(canvas, Offset offset) {
    clock.paintStarted();
    super.paint(canvas, offset);
    child?.paint(canvas, offset);
    clock.paintEnded();
  }
}

/// Runs every workload at every declared size and writes the budget
/// checks.
Future<void> runRender(
  Evidence evidence, {
  Iterable<String>? only,
  void Function(String)? progress,
}) async {
  final results = <Map<String, Object?>>[];
  for (final MapEntry(key: sizeName, value: (columns, rows))
      in declaredSizes.entries) {
    for (final w in workloads()) {
      if (only != null && !only.contains(w.id)) continue;
      progress?.call('render $sizeName (${w.id})');
      final r = await measure(w.id, columns, rows, renderer: evidence.renderer);
      r['size'] = sizeName;
      results.add(r);
      final p95 = (r['total_us'] as Map)['p95'] as int;
      final append = w.id == 'b';
      final budget = append ? appendBudgetMicros : redrawBudgetMicros;
      evidence.check(
        '$sizeName (${w.id}) p95 ${append ? 'append' : 'redraw'} '
        '≤ ${budget % 1000 == 0 ? budget ~/ 1000 : budget / 1000} ms',
        pass: p95 <= budget,
        detail: {'p95_us': p95},
      );
    }
  }
  evidence.data['workloads'] = results;
  evidence.data['measured_boundaries'] =
      'one monotonic stopwatch per frame: layout_paint = frame start to '
      'the end of the root paint (build included); diff = to the first '
      'backend write; emission = time inside the backend writes; total = '
      'the whole frame';
  evidence.data['terminal_flush'] =
      'not measured here: null sink; flush time is per terminal';
}
