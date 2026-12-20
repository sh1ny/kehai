import 'dart:io';

import 'package:kehai/kehai.dart';
import 'package:path/path.dart' as p;

import 'fake_bin.dart';
import 'fake_provider.dart';
import 'grant_support.dart';
import 'rpc_support.dart';
import 'session_support.dart';

/// A model call of [name] with [input].
ToolCall modelCall(String id, String name, String args) =>
    ToolCall(callId: id, name: name, argumentsJson: args);

/// The end of a model step that called tools.
const toolUse = Completed(StopReason.toolUse);

/// An RPC rig whose engine has the real permission gate, a session-grant
/// table and a POSIX shell whose direct starts go through a seam.
final class GrantRig {
  GrantRig._(this.rig, this.grants, this.bin, this.workspace, this.file);

  /// Starts the rig over the model [steps].
  ///
  /// [workspace] defaults to a fresh real directory. Programs live in [bin],
  /// outside it.
  static Future<GrantRig> start(
    List<List<ProviderEvent>> steps, {
    Directory? workspace,
    SessionGrants? grants,
  }) async {
    final root = Directory((await tempDir()).resolveSymbolicLinksSync());
    final ws = workspace ?? (Directory(p.join(root.path, 'ws'))..createSync());
    final bin = fakeBin(Directory(p.join(root.path, 'bin')), ['dart', 'rg']);
    final table = grants ?? SessionGrants();
    final environment = {'PATH': bin.path};
    final file = CountingTool();
    final rig = await rpcRig(
      FakeProvider.steps(steps),
      kehaiHome: true,
      workspace: ws,
      grants: table,
      environment: environment,
      posixShell: true,
      shell: ShellDetection.found(
        ShellInfo(
          kind: ShellKind.bash,
          executable: p.join(root.path, 'no-shell', 'sh'),
        ),
      ),
      tools: {
        'bash': BashTool(
          environment: environment,
          start: (executable, args, cwd) =>
              Process.start(Platform.resolvedExecutable, ['--version']),
        ),
        'write': file,
      },
    );
    await rig.nextOfType('snapshot');
    return GrantRig._(rig, table, bin, ws, file);
  }

  /// The rig.
  final RpcRig rig;

  /// The engine's grant table.
  final SessionGrants grants;

  /// The directory on `PATH`.
  final Directory bin;

  /// The workspace as given.
  final Directory workspace;

  /// The counting stand-in for `write`.
  final CountingTool file;

  /// The canonical path of [program] in [bin].
  String program(String program) =>
      File(p.join(bin.path, Platform.isWindows ? '$program.exe' : program))
          .resolveSymbolicLinksSync();

  /// Submits request `r1`.
  void submit() =>
      rig.send({'type': 'submit', 'id': 'r1', 'text': 'go', 'turn': 0});

  /// The item of the prompt number [index] (0-based).
  Future<Map<String, Object?>> prompt([int index = 0]) async {
    while (rig.ofType('prompt').length <= index) {
      await rig.nextOfType('prompt', from: rig.events.length);
    }
    return rig.ofType('prompt')[index]['item']! as Map<String, Object?>;
  }

  /// Sends `answer` for [item] and returns its `reply` or `error`.
  Future<Map<String, Object?>> answer(
    Map<String, Object?> item,
    String text, {
    int? prefix,
  }) {
    final from = rig.events.length;
    rig.send({
      'type': 'answer',
      'key': item['key'],
      'text': text,
      'prefix': ?prefix,
    });
    return rig.answerTo('answer', from: from);
  }

  /// Waits for request `r1` to settle.
  Future<void> settled() => rig.requestSettled('r1');
}
