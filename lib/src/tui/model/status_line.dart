/// The status line, the `/sense` and `/context` views and the usage footer:
/// text built from the engine's selection, compaction status and tree.
library;

import '../safe_text.dart';

/// The separator between status segments.
const statusSeparator = ' · ';

/// The columns [text] takes once made safe.
int columnsOf(String text) => runColumns(safeRow(text));

/// The context segment of compaction [status]: `<used> / <capacity>`, with
/// `estimated` after an estimated usage and `unknown` for whichever of the
/// two is unknown. Null without a status.
String? contextSegment(Map<String, Object?>? status) {
  if (status == null) return null;
  final used = status['used'];
  final window = status['window'];
  final quality = status['budgetQuality'];
  final usage = used is int
      ? (quality is String && quality.startsWith('estimated')
            ? '$used estimated'
            : '$used')
      : 'usage unknown';
  return '$usage / ${window is int ? window : 'unknown'}';
}

/// Whether compaction [status] reports its policy stopped or unsupported.
bool compactionStopped(Map<String, Object?>? status) =>
    status != null &&
    (status['capability'] == 'stopped' ||
        status['capability'] == 'unsupported');

/// The status line at [width] columns.
///
/// Segments drop in a fixed order until the line fits: the session id, the
/// job count, the path (shortened to its last part, then dropped), the
/// notices, then the context. Model and effort stay; a model id that still
/// does not fit is cut in the middle so that it looks like none of the
/// other [models], or shown as `model <i> of <n>` when no cut does.
String statusLine({
  required int width,
  required String? model,
  String? effort,
  bool modelNextTurn = false,
  bool effortNextTurn = false,
  List<String> models = const [],
  String? context,
  List<String> notices = const [],
  String? workspace,
  int? jobs,
  String? session,
}) {
  String? next(String? text, bool marked) =>
      text == null ? null : (marked ? '$text (next turn)' : text);
  final effortText = next(effort, effortNextTurn);
  String build({
    String? modelText,
    bool withContext = true,
    bool withNotices = true,
    String? path,
    bool withJobs = true,
    bool withSession = true,
  }) => [
    ?next(modelText, modelNextTurn),
    ?effortText,
    if (withContext) ?context,
    if (withNotices) ...notices,
    ?path,
    if (withJobs && jobs != null) '$jobs jobs',
    if (withSession && session != null) 'session $session',
  ].join(statusSeparator);

  bool fits(String line) => columnsOf(line) <= width;
  final shortPath = workspace == null ? null : _lastPart(workspace);
  final tries = [
    () => build(modelText: model, path: workspace),
    () => build(modelText: model, path: workspace, withSession: false),
    () => build(
      modelText: model,
      path: workspace,
      withSession: false,
      withJobs: false,
    ),
    () => build(
      modelText: model,
      path: shortPath,
      withSession: false,
      withJobs: false,
    ),
    () => build(modelText: model, withSession: false, withJobs: false),
    () => build(
      modelText: model,
      withSession: false,
      withJobs: false,
      withNotices: false,
    ),
  ];
  for (final attempt in tries) {
    final line = attempt();
    if (fits(line)) return line;
  }
  final rest = build(
    withSession: false,
    withJobs: false,
    withNotices: false,
    withContext: false,
  );
  if (model == null) return rest;
  final suffix = modelNextTurn ? ' (next turn)' : '';
  final tail = rest.isEmpty ? '' : '$statusSeparator$rest';
  final room = width - columnsOf(suffix) - columnsOf(tail);
  final shown = fitModel(model, models, room);
  return '$shown$suffix$tail';
}

/// [model] cut in the middle to fit [room] columns so that it looks like
/// no other id of [models]; `model <i> of <n>` when no cut does.
String fitModel(String model, List<String> models, int room) {
  if (columnsOf(model) <= room) return model;
  final others = [
    for (final m in models)
      if (m != model) m,
  ];
  final keep = room - 1;
  if (keep >= 2) {
    // Try the even split first, then every other split.
    final half = keep ~/ 2;
    final tails = [keep - half, for (var t = 1; t < keep; t++) t];
    for (final t in tails) {
      final form = _cut(model, keep - t, t);
      if (others.every((o) => _cutTo(o, room, keep - t, t) != form)) {
        return form;
      }
    }
  }
  final index = models.indexOf(model);
  final n = models.isEmpty ? 1 : models.length;
  return 'model ${index < 0 ? n : index + 1} of $n';
}

String _cut(String id, int head, int tail) {
  final runes = id.runes.toList();
  return '${String.fromCharCodes(runes.take(head))}…'
      '${String.fromCharCodes(runes.skip(runes.length - tail))}';
}

/// How [id] is drawn in [room] columns with the same split.
String _cutTo(String id, int room, int head, int tail) =>
    columnsOf(id) <= room ? id : _cut(id, head, tail);

String _lastPart(String path) {
  final parts = path.split(RegExp(r'[\\/]')).where((p) => p.isNotEmpty);
  return parts.isEmpty ? path : '…/${parts.last}';
}

/// The `/sense` view of [steps], the mirror's `body/steps`: the block of
/// the latest step that admitted one, labelled with that step, its tokens
/// against the cap recorded with it, and [currentCap] when that differs.
List<String> senseLines(Map<Object?, Object?> steps, {int? currentCap}) {
  final keys = steps.keys.whereType<String>().toList()..sort();
  for (final key in keys.reversed) {
    final step = steps[key];
    if (step is! Map) continue;
    final block = step['sensorium'];
    if (block is! Map) continue;
    final text = block['text'];
    final tokens = block['tokens'];
    final cap = block['maxTokens'];
    final number = int.tryParse(key.startsWith('s-') ? key.substring(2) : key);
    final folds = block['folds'];
    return [
      'admitted for step ${number ?? key}',
      [
        cap is int ? '$tokens / $cap tokens' : '$tokens tokens',
        if (currentCap != null && cap is int && currentCap != cap)
          'current cap $currentCap',
      ].join(statusSeparator),
      if (folds is List && folds.isNotEmpty) 'folded: ${folds.join(', ')}',
      '',
      ...(text is String ? text : '').split('\n'),
    ];
  }
  return const ['no sensorium block admitted yet'];
}

/// The `/context` view of compaction [status], in full.
List<String> contextLines(Map<String, Object?>? status) {
  if (status == null) return const ['no compaction status yet'];
  String field(String key) {
    final value = status[key];
    return value == null ? 'unknown' : '$value';
  }

  final used = status['used'];
  return [
    'provider ${field('provider')} · route ${field('route')}',
    'model ${field('model')}',
    'policy ${field('strategy')} at ${field('threshold')}'
        ' (strategy from ${field('strategySource')},'
        ' threshold from ${field('thresholdSource')})',
    'capability ${field('capability')}: ${field('capabilityReason')}',
    'boundary ${field('boundary')}',
    'usage ${used is int ? '$used' : 'unknown'}'
        ' / window ${field('window')} (${field('windowSource')})',
    'budget quality ${field('budgetQuality')}',
    'calibration ${field('calibration')}',
  ];
}

/// The footer of a settled exchange from its [steps]' recorded usage, with
/// the [elapsed] time when this client saw it start and end. A step with
/// no usage makes the whole exchange's usage unknown.
String usageFooter(List<Map<Object?, Object?>> steps, {Duration? elapsed}) {
  var input = 0;
  var cached = 0;
  var output = 0;
  var known = steps.isNotEmpty;
  for (final step in steps) {
    final usage = step['usage'];
    if (usage is! Map || usage['input'] is! int || usage['output'] is! int) {
      known = false;
      break;
    }
    input += usage['input'] as int;
    output += usage['output'] as int;
    final c = usage['cachedInput'];
    if (c is int) cached += c;
  }
  return [
    if (known) ...[
      '$input input tokens',
      '$cached cached',
      '$output output tokens',
    ] else
      'usage unknown',
    if (elapsed != null) '${elapsed.inSeconds}s',
  ].join(statusSeparator);
}
