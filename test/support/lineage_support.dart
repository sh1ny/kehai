import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:kehai/kehai.dart';

import 'loop_support.dart';
import 'session_support.dart';

/// A committed compaction item [id].
Map<String, Object?> cut(String id) => {
  'type': 'compaction',
  'item': {'type': 'compaction', 'id': id, 'encrypted_content': 'cipher-$id'},
};

/// A committed reasoning item [id].
Map<String, Object?> thought(String id) => {
  'type': 'reasoning',
  'item': {'type': 'reasoning', 'id': id, 'encrypted_content': 'r-$id'},
};

String _digest(Object value) =>
    sha256.convert(utf8.encode(jsonEncode(value))).toString();

/// The lineage a builder of [model] with no tools and default instructions
/// computes, with [instructions] in place of their digest when given.
Map<String, Object?> lineageOf(String model, {String? instructions}) => {
  'provider': 'openai',
  'route': 'chatgpt-account',
  'model': model,
  'instructions': instructions ?? _digest(composeInstructions()),
  'tools': _digest([]),
};

/// A request builder for [model] with no tools.
RequestBuilder builderFor(SessionWriter w, String model) => RequestBuilder(
  sessionDir: w.sessionDir,
  model: model,
  workspaceName: 'test',
  tools: const [],
  estimateRequest: (r) => r.items.fold(0, (n, i) => n + estimateItem(i)),
);

/// Seeds completed step [turn] of exchange 1 with [output], recorded under
/// [model] with [lineage] (by default the one [model]'s builder computes).
Future<void> lineageStep(
  SessionWriter w,
  int turn,
  List<Map<String, Object?>> output, {
  required String model,
  Map<String, Object?>? lineage,
}) async {
  await seedStep(w, turn, exchange: 1, output: output);
  await w.apply(
    rec(turn, 'body/steps/s-${pad8(turn)}', Op.merge, {
      'model': model,
      'lineage': lineage ?? lineageOf(model),
    }),
  );
}

/// The opaque reasoning ids in [request].
List<Object?> reasoningIds(BuiltRequest request) => [
  for (final item in request.request.items.whereType<OpaqueReasoningItem>())
    item.json['id'],
];
