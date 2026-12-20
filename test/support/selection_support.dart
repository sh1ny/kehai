import 'dart:io';

import 'package:kehai/kehai.dart';
import 'package:path/path.dart' as p;

import 'fake_provider.dart';
import 'lineage_support.dart';
import 'loop_support.dart';
import 'session_support.dart';

const toolUse = Completed(StopReason.toolUse);
const endTurn = Completed(StopReason.endTurn);

/// A model call of tool [name] with [args].
ToolCall callOf(String id, String name, [String args = '{}']) =>
    ToolCall(callId: id, name: name, argumentsJson: args, outputIndex: 0);

/// A step that ends with [text].
List<ProviderEvent> textOnly(String text) => [
  TextDelta(text, outputIndex: 0),
  endTurn,
];

/// A tool that runs [body] and succeeds.
final class HookTool implements Tool {
  HookTool(this.body);

  final Future<void> Function(ToolContext context) body;

  @override
  Future<ToolOutcome> run(
    ToolContext context,
    Map<String, Object?> input,
  ) async {
    await body(context);
    return const ToolOutcome(summary: 'ok');
  }
}

/// An agent tool that records each child argv and starts nothing.
final class ChildLaunches {
  final List<List<String>> argv = [];

  late final AgentTool tool = AgentTool(
    engine: (args) {
      argv.add(List.of(args));
      return (executable: 'not-started', arguments: args);
    },
  );

  /// The value after [flag] in launch [index], or null.
  String? valueOf(int index, String flag) {
    final args = argv[index];
    final at = args.indexOf(flag);
    return at < 0 ? null : args[at + 1];
  }
}

/// Writes agent role [name] with an optional [model] alias into [workspace].
void writeRole(Directory workspace, String name, {String? model}) {
  final roles = Directory(p.join(workspace.path, '.claude', 'agents'))
    ..createSync(recursive: true);
  File(p.join(roles.path, '$name.md')).writeAsStringSync(
    '---\nname: $name\ndescription: Does $name work\n'
    '${model == null ? '' : 'model: $model\n'}---\nBody of $name.\n',
  );
}

/// One session's writer, runtime, provider and driver.
final class SelectionRig {
  SelectionRig._(
    this.writer,
    this.io,
    this.runtime,
    this.provider,
    this.driver,
  );

  final SessionWriter writer;
  final HookedIo io;
  final ToolRuntime runtime;
  final FakeProvider provider;
  final ExchangeDriver driver;

  static Future<SelectionRig> create(
    List<List<ProviderEvent>> steps, {
    String model = 'm1',
    String? effort,
    List<ModelInfo> models = const [],
    Map<String, Tool> tools = const {},
    Directory? workspace,
    UserConfig config = const UserConfig(),
  }) async {
    final root = await tempDir();
    final ws = workspace ?? (Directory(p.join(root.path, 'ws'))..createSync());
    Directory(p.join(ws.path, '.git')).createSync(recursive: true);
    final (writer, io) = await createHooked(Directory(p.join(root.path, 's')));
    final home = Directory(p.join(root.path, 'home'))..createSync();
    final runtime = await ToolRuntime.attach(
      writer,
      ResultStore(writer.sessionDir),
      workspace: ws,
      tools: tools,
      gate: const AllowAllStage(),
      kehaiHome: home,
      model: model,
      effort: effort,
      config: config,
    );
    final provider = FakeProvider.steps(steps);
    final driver = ExchangeDriver(
      writer: writer,
      runtime: runtime,
      provider: provider,
      model: model,
      effort: effort,
      models: models,
    );
    return SelectionRig._(writer, io, runtime, provider, driver);
  }

  /// Submits [text] and awaits its exchange.
  Future<ExchangeResult> run(String id, String text) async {
    final outcome = await driver.submit(
      id: id,
      text: text,
      turn: writer.currentTurn,
    );
    return (outcome as SubmitAdmitted).done;
  }

  /// The efforts the provider was sent, in order.
  List<String?> get sentEfforts => [
    for (final r in provider.requests) r.reasoningEffort,
  ];

  /// The models the provider was sent, in order.
  List<String> get sentModels => [for (final r in provider.requests) r.model];

  /// The recorded steps, in order.
  List<Map<String, Object?>> get steps {
    final node = writer.tree.get(SessionPath.parse('body/steps'));
    if (node is! Map<String, Object?>) return const [];
    return [for (final v in node.values) v! as Map<String, Object?>];
  }

  Future<void> close() async {
    await runtime.close();
    await driver.close();
    await writer.close();
  }
}

/// A reasoning item [id] the provider returns at output [index].
ProviderEvent reasoningOut(String id, {int index = 0}) => OpaqueItem({
  'type': 'reasoning',
  'id': id,
  'encrypted_content': 'r-$id',
}, outputIndex: index);

/// The lineage recorded on step [turn].
Map<String, Object?> recordedLineage(SessionWriter w, int turn) =>
    (w.tree.get(SessionPath.parse('body/steps/s-${pad8(turn)}'))!
            as Map<String, Object?>)['lineage']!
        as Map<String, Object?>;

/// Seeds completed step [turn] of exchange [exchange] holding compaction
/// item [id], made under [model] with [lineage] otherwise unchanged.
Future<void> seedBoundary(
  SessionWriter w,
  int turn, {
  required int exchange,
  required String model,
  required Map<String, Object?> lineage,
  String id = 'A',
}) async {
  await seedStep(w, turn, exchange: exchange, output: [cut(id)]);
  await w.apply(
    rec(turn, 'body/steps/s-${pad8(turn)}', Op.merge, {
      'model': model,
      'lineage': {...lineage, 'model': model},
    }),
  );
}
