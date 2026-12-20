/// Runs `kehai` and its `kehai rpc` engine as processes against the
/// loopback fake, for the line client's end-to-end tests.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:kehai/kehai.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'fake_openai.dart';
import 'login_support.dart';

/// A started `kehai` client with its output collected.
final class Client {
  Client._(this.process) {
    process.stdout
        .transform(utf8.decoder)
        .listen((chunk) => _stdout.write(chunk));
    process.stderr
        .transform(utf8.decoder)
        .listen((chunk) => _stderr.write(chunk));
  }

  final Process process;
  final StringBuffer _stdout = StringBuffer();
  final StringBuffer _stderr = StringBuffer();

  /// Everything written to standard output so far.
  String get stdoutText => _stdout.toString();

  /// Everything written to standard error so far.
  String get stderrText => _stderr.toString();

  /// Waits until standard output satisfies [test].
  Future<void> untilOut(bool Function(String text) test) async {
    final deadline = DateTime.now().add(const Duration(seconds: 90));
    while (!test(stdoutText)) {
      if (DateTime.now().isAfter(deadline)) {
        fail('timed out; stdout:\n$stdoutText\nstderr:\n$stderrText');
      }
      await Future<void>.delayed(const Duration(milliseconds: 25));
    }
  }

  /// The exit code, after standard output and error were drained.
  Future<int> exitCode() async {
    final code = await process.exitCode.timeout(
      const Duration(seconds: 90),
      onTimeout: () {
        process.kill();
        fail('kehai did not exit; stdout:\n$stdoutText\nstderr:\n$stderrText');
      },
    );
    await pumpEventQueue();
    return code;
  }
}

/// The client's link to an engine child started by the test, which sets the
/// environment and working directory that the default starter cannot.
final class ChildEngine implements EngineLink {
  ChildEngine(this._process)
    : events = _process.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .map((line) => jsonDecode(line) as Map<String, Object?>);

  final Process _process;

  @override
  final Stream<Map<String, Object?>> events;

  @override
  void send(Map<String, Object?> command) =>
      _process.stdin.writeln(jsonEncode(command));

  @override
  Future<void> closeInput() => _process.stdin.close();

  @override
  Future<int> get exitCode => _process.exitCode;

  @override
  void kill() => _process.kill();
}

Future<Client> startClient(
  List<String> args, {
  required TestHome home,
  required Directory workspace,
  FakeOpenAi? fake,
}) async {
  final root = Directory.current.path;
  final process = await Process.start(
    Platform.resolvedExecutable,
    [
      '--packages=${p.join(root, '.dart_tool', 'package_config.json')}',
      p.join(root, 'bin', 'kehai.dart'),
      ...args,
    ],
    workingDirectory: workspace.path,
    environment: {
      'KEHAI_HOME': home.path,
      if (fake != null) 'KEHAI_OPENAI_ISSUER': fake.issuer,
      if (fake != null) 'KEHAI_OPENAI_API_BASE': fake.apiBase,
    },
  );
  addTearDown(process.kill);
  return Client._(process);
}

/// Starts `kehai rpc` with [args] as a child in [workspace], with [home] as
/// its Kehai home and [fake] as its backend.
Future<ChildEngine> startChildEngine(
  List<String> args, {
  required TestHome home,
  required Directory workspace,
  required FakeOpenAi fake,
}) async {
  final root = Directory.current.path;
  final process = await Process.start(
    Platform.resolvedExecutable,
    [
      '--packages=${p.join(root, '.dart_tool', 'package_config.json')}',
      p.join(root, 'bin', 'kehai.dart'),
      'rpc',
      ...args,
    ],
    workingDirectory: workspace.path,
    environment: {
      'KEHAI_HOME': home.path,
      'KEHAI_OPENAI_ISSUER': fake.issuer,
      'KEHAI_OPENAI_API_BASE': fake.apiBase,
    },
  );
  addTearDown(process.kill);
  process.stderr.drain<void>();
  return ChildEngine(process);
}

/// A fresh workspace directory, removed after the test.
Directory testWorkspace() {
  final workspace = Directory.systemTemp.createTempSync('kehai_ws_');
  addTearDown(() {
    try {
      if (workspace.existsSync()) workspace.deleteSync(recursive: true);
    } on FileSystemException {
      // A process may still hold its working directory on Windows.
    }
  });
  return workspace;
}
