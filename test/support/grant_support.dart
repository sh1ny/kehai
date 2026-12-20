import 'dart:convert';
import 'dart:io';

import 'package:kehai/kehai.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'answerer_support.dart';
import 'fake_bin.dart';
import 'session_support.dart';

/// One process start the direct-start seam saw.
typedef SeenStart = ({String executable, List<String> args, String cwd});

/// A tool that counts its runs and returns `ran`.
final class CountingTool implements Tool {
  /// Creates the tool.
  CountingTool();

  /// How many times it ran.
  int runs = 0;

  @override
  Future<ToolOutcome> run(
    ToolContext context,
    Map<String, Object?> input,
  ) async {
    runs++;
    return const ToolOutcome(summary: 'ran');
  }
}

/// A runtime over a fresh session with a real permission gate, a recording
/// answerer and session grants, for the session-grant tests.
///
/// Programs live in [bin], outside the workspace; `bash` runs on a POSIX
/// shell by default, and its direct starts go through a seam that records
/// them in [starts] and starts the Dart executable instead, so no shell and
/// no named program ever runs.
final class GrantHarness {
  GrantHarness._(
    this.root,
    this.workspace,
    this.home,
    this.bin,
    this.writer,
    this.io,
    this.runtime,
    this.answerer,
    this.grants,
    this.fileTool,
  );

  /// Creates the harness.
  ///
  /// [posixShell] false makes the session a PowerShell one. [hooks] runs
  /// before the gate. [gate] wraps the real gate (for a slow stage).
  /// [seams] are the runtime's test seams; [programs] the names put in
  /// [bin]; [config] the user configuration.
  static Future<GrantHarness> create({
    bool posixShell = true,
    bool yolo = false,
    CallStage? hooks,
    CallStage Function(PermissionGate gate)? gate,
    ToolRuntimeSeams seams = const ToolRuntimeSeams(),
    List<String> programs = const ['dart', 'rg', 'git', 'rm', 'run-tool'],
    UserConfig config = const UserConfig(),
    SessionGrants? grants,
    bool realFileTools = false,
    GrantHarness? reopen,
  }) async {
    final Directory root, workspace, home, bin;
    final SessionWriter writer;
    late final HookedIo io;
    if (reopen == null) {
      root = Directory((await tempDir()).resolveSymbolicLinksSync());
      workspace = Directory(p.join(root.path, 'ws'))..createSync();
      Directory(p.join(workspace.path, 'lib')).createSync();
      Directory(p.join(workspace.path, 'packages', 'x'))
          .createSync(recursive: true);
      home = Directory(p.join(root.path, 'home'))..createSync();
      bin = fakeBin(Directory(p.join(root.path, 'bin')), programs);
      (writer, io) = await createHooked(
        Directory(p.join(root.path, 'session')),
      );
    } else {
      (root, workspace, home, bin) = (
        reopen.root,
        reopen.workspace,
        reopen.home,
        reopen.bin,
      );
      await reopen.runtime.close();
      await reopen.writer.close();
      writer = await SessionWriter.open(
        reopen.writer.sessionDir,
        decorate: (inner) => io = HookedIo(inner),
      );
      addTearDown(writer.close);
    }
    final pre = Directory(p.join(root.path, 'pre'))
      ..createSync(recursive: true);
    final path = '${pre.path}${Platform.isWindows ? ';' : ':'}${bin.path}';
    final answerer = RecordingAnswerer();
    final table = grants ?? SessionGrants();
    final channel = PromptChannel(answerer);
    final real = PermissionGate(
      workspace: workspace,
      kehaiHome: home,
      prompts: channel,
      config: config,
      yolo: yolo,
      posixShell: posixShell,
      environment: {'PATH': path},
      grants: table,
    );
    final fileTool = CountingTool();
    final starts = <SeenStart>[];
    final runtime = await ToolRuntime.attach(
      writer,
      ResultStore(writer.sessionDir),
      workspace: workspace,
      kehaiHome: home,
      config: config,
      yolo: yolo,
      answerer: answerer,
      gate: gate == null ? real : gate(real),
      hooks: hooks,
      grants: table,
      seams: seams,
      posixShell: posixShell,
      shell: ShellDetection.found(
        ShellInfo(
          kind: posixShell ? ShellKind.bash : ShellKind.pwsh,
          // Never started: a shell launch fails, so a test sees it.
          executable: p.join(root.path, 'no-shell', 'sh'),
        ),
      ),
      tools: {
        'bash': BashTool(
          environment: {'PATH': path},
          start: (executable, args, cwd) {
            starts.add((executable: executable, args: args, cwd: cwd));
            return Process.start(Platform.resolvedExecutable, ['--version']);
          },
        ),
        if (!realFileTools) ...{
          'write': fileTool,
          'read': fileTool,
          'edit': fileTool,
        },
      },
    );
    addTearDown(runtime.close);
    return GrantHarness._(
        root,
        workspace,
        home,
        bin,
        writer,
        io,
        runtime,
        answerer,
        table,
        fileTool,
      )
      .._starts = starts
      .._prompts = channel
      ..gate = real
      ..pre = pre;
  }

  /// The temporary root holding everything below.
  final Directory root;

  /// The workspace (a real path).
  final Directory workspace;

  /// The Kehai home.
  final Directory home;

  /// The directory on `PATH`, outside the workspace.
  final Directory bin;

  /// The session writer.
  final SessionWriter writer;

  /// The journal I/O hooks.
  final HookedIo io;

  /// The runtime.
  final ToolRuntime runtime;

  /// The answerer the prompts reach.
  final RecordingAnswerer answerer;

  /// The grant table the gate and the runtime share.
  final SessionGrants grants;

  /// The counting stand-in for `write`, `read` and `edit`.
  final CountingTool fileTool;

  /// The real permission gate.
  late final PermissionGate gate;

  /// A directory on `PATH` before [bin], empty at first: a program put here
  /// resolves before the one in [bin].
  late final Directory pre;

  late List<SeenStart> _starts;
  late PromptChannel _prompts;

  /// The direct starts the seam saw, in order.
  List<SeenStart> get starts => _starts;

  /// The channel the gate's prompts go through.
  PromptChannel get prompts => _prompts;

  int _prompted = 0;

  /// Runs the call [id] of [tool] with [input].
  Future<String> call(
    String id,
    String tool,
    Map<String, Object?> input,
  ) async => (await runtime.run(
    ToolCall(callId: id, name: tool, argumentsJson: jsonEncode(input)),
  )).output;

  /// Runs `bash` [command], in [cwd] when given.
  Future<String> bash(String id, String command, {String? cwd}) =>
      call(id, 'bash', {'command': command, 'cwd': ?cwd});

  /// The next prompt that reaches the answerer.
  Future<PromptItem> nextPrompt() => answerer.item(_prompted++);

  /// How many prompts reached the answerer.
  int get promptCount => answerer.items.length;

  /// Answers [item] with [text] and [prefix]; returns the refusal or null.
  String? answer(PromptItem item, String text, {int? prefix}) =>
      prompts.reply(item.key, text, prefix: prefix);

  /// Runs [command] as call [id], answers its prompt `allow-session` with
  /// [prefix], and waits for the call.
  Future<PromptItem> grantCommand(
    String id,
    String command, {
    int? prefix,
    String? cwd,
  }) async {
    final done = bash(id, command, cwd: cwd);
    final item = await nextPrompt();
    expect(
      answer(item, 'allow-session', prefix: prefix ?? _proposed(item)),
      isNull,
    );
    await done;
    return item;
  }

  /// Runs [tool] on [path] as call [id], answers its prompt
  /// `allow-session`, and waits for the call.
  Future<PromptItem> grantPath(String id, String tool, String path) async {
    final done = call(id, tool, _fileInput(tool, path));
    final item = await nextPrompt();
    expect(answer(item, 'allow-session'), isNull);
    await done;
    return item;
  }

  /// The input of a call of file [tool] on [path].
  static Map<String, Object?> _fileInput(String tool, String path) =>
      switch (tool) {
        'write' => {'path': path, 'content': 'x\n'},
        'edit' => {
          'path': path,
          'anchors': <String>[],
          'ops': [
            {'op': 'delete', 'start': 1, 'end': 1},
          ],
        },
        _ => {'path': path},
      };

  /// Runs file [tool] on [path] as call [id].
  Future<String> file(String id, String tool, String path) =>
      call(id, tool, _fileInput(tool, path));

  static int? _proposed(PromptItem item) => switch (item.grant) {
    {'kind': 'prefix', 'proposed': final int n} => n,
    _ => null,
  };

  /// The call node of [id].
  Map<String, Object?> node(String id) =>
      writer.tree.get(SessionPath.parse('body/calls/${callKey(id)}'))!
          as Map<String, Object?>;

  /// The permission record of call [id].
  Map<String, Object?> permission(String id) =>
      node(id)['permission']! as Map<String, Object?>;

  /// The canonical path of [program] in [bin].
  String program(String program) =>
      File(p.join(bin.path, Platform.isWindows ? '$program.exe' : program))
          .resolveSymbolicLinksSync();

  /// Puts an executable [name] in [pre], so it resolves first.
  void shadow(String name) => fakeBin(pre, [name]);

  /// The stage call of `bash` [command] for the gate, keyed by [id].
  StageCall stageBash(String id, String command, {String? cwd}) => StageCall(
    tool: 'bash',
    callKey: callKey(id),
    callId: id,
    input: {'command': command, 'cwd': ?cwd},
  );

  /// Makes a file in the workspace.
  File put(String relative, [String content = 'x\n']) =>
      File(p.join(workspace.path, relative))
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(content);

  /// Fills the table with [count] installed path grants of a `read` tool.
  void fill(int count) {
    for (var i = 0; i < count; i++) {
      grants
          .reserve(
            (id) => PathGrant(
              id: id,
              call: 'c-fill$i',
              tool: 'read',
              path: p.join(root.path, 'fill', '$i'),
            ),
          )!
          .install();
    }
  }

  /// Appends a turn marker, ending the current turn.
  Future<void> nextTurn() => writer.apply(
    JournalRecord(
      turn: writer.currentTurn + 1,
      path: 'body/markers/m-${writer.currentTurn + 1}',
      op: Op.set,
      value: true,
    ),
  );
}

/// Whether file symlinks can be made here; Windows needs a privilege.
final Object? fileLinksSkip = Platform.isWindows
    ? 'file symlinks need privileges on Windows'
    : null;
