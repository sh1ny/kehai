import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:kehai/src/cli/cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'fake_openai.dart';
import 'gated_sink.dart';
import 'login_support.dart';

/// `kehai rpc` run in this process through the executable's finalization,
/// with fake standard streams and an injected process exit.
final class InProcessEngine {
  InProcessEngine._(this.stdin, this.stdout, this.stderr);

  /// The engine's standard input.
  final StreamController<List<int>> stdin;

  /// The engine's standard output, gated so a test can hold or fail a flush.
  final GatedSink stdout;

  /// The engine's standard error.
  final GatedSink stderr;

  /// Every line written to standard output, decoded, in order.
  final List<Map<String, Object?>> lines = [];

  /// Completes with the code passed to the injected exit.
  final Completer<int> exited = Completer<int>();

  /// Flushes of standard output started when [exited] completed.
  late int stdoutFlushesAtExit;

  /// Flushes of standard error started when [exited] completed.
  late int stderrFlushesAtExit;

  /// Writes [command] as one line.
  void send(Map<String, Object?> command) =>
      stdin.add(utf8.encode('${jsonEncode(command)}\n'));

  /// Waits for the first line satisfying [test].
  Future<Map<String, Object?>> lineWhere(
    bool Function(Map<String, Object?> line) test,
  ) async {
    for (var i = 0; ; i++) {
      for (final line in lines) {
        if (test(line)) return line;
      }
      if (exited.isCompleted) fail('the engine exited; lines:\n$lines');
      if (i > 2000000) fail('no such line:\n$lines');
      await Future<void>.delayed(Duration.zero);
    }
  }

  /// Waits for the injected exit, with a hang guard.
  Future<int> exitCode() => exited.future.timeout(const Duration(seconds: 60));

  /// The session directory named by `hello`, under [home].
  Directory sessionDir(TestHome home) {
    final hello = lines.firstWhere((l) => l['type'] == 'hello');
    final root = Directory(p.join(home.path, 'sessions'));
    for (final entity in root.listSync(recursive: true)) {
      if (entity is Directory && p.basename(entity.path) == hello['session']) {
        return entity;
      }
    }
    fail('no session directory for ${hello['session']}');
  }
}

/// Starts `kehai rpc [args]` in this process for [workspace]; [beforeStart]
/// runs first, so it can hold the first flush.
InProcessEngine startInProcess(
  List<String> args, {
  required TestHome home,
  required Directory workspace,
  FakeOpenAi? fake,
  void Function(InProcessEngine engine)? beforeStart,
}) {
  final out = StreamController<List<int>>();
  final err = StreamController<List<int>>();
  final engine = InProcessEngine._(
    StreamController<List<int>>(),
    GatedSink(IOSink(out)),
    GatedSink(IOSink(err)),
  );
  out.stream
      .transform(utf8.decoder)
      .transform(const LineSplitter())
      .listen(
        (line) => engine.lines.add(jsonDecode(line) as Map<String, Object?>),
      );
  err.stream.listen((_) {});
  beforeStart?.call(engine);
  unawaited(
    runExecutable(
      ['rpc', ...args],
      out: engine.stdout,
      err: engine.stderr,
      input: engine.stdin.stream,
      workspace: workspace,
      environment: {
        'KEHAI_HOME': home.path,
        if (fake != null) 'KEHAI_OPENAI_ISSUER': fake.issuer,
        if (fake != null) 'KEHAI_OPENAI_API_BASE': fake.apiBase,
      },
      exit: (code) {
        engine
          ..stdoutFlushesAtExit = engine.stdout.started
          ..stderrFlushesAtExit = engine.stderr.started;
        engine.exited.complete(code);
      },
    ),
  );
  return engine;
}
