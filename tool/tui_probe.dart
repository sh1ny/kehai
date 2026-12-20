/// The terminal qualification probe: gates G1 to G4 of the fullscreen
/// client, each writing a pass or fail evidence file.
///
/// ```sh
/// dart run tool/tui_probe.dart keys    [--bytes <recording.json>] [--record <file>] [--out <file>]
/// dart run tool/tui_probe.dart paste   [--bytes <raw input>] [--record <file>] [--out <file>]
/// dart run tool/tui_probe.dart binding [--out <file>]
/// dart run tool/tui_probe.dart render  [--workloads a,b,...] [--out <file>]
/// ```
///
/// Without `--bytes`, `keys` and `paste` read the terminal they run in and
/// ask for each chord or for the paste. `--record` saves what arrived, so a
/// live run can be replayed with `--bytes`. Exit status: 0 when every check
/// passed, 1 when one failed, 64 on a usage error.
library;

import 'dart:convert';
import 'dart:io';

import 'package:args/args.dart';
import 'package:kehai/src/tui/input/events.dart';

import 'src/tui_probe/binding.dart';
import 'src/tui_probe/evidence.dart';
import 'src/tui_probe/keys.dart';
import 'src/tui_probe/live_input.dart';
import 'src/tui_probe/paste.dart';
import 'src/tui_probe/pty_linux.dart';
import 'src/tui_probe/render.dart';

Future<void> main(List<String> args) async {
  exitCode = await runProbe(args);
}

ArgParser _parser() {
  final parser = ArgParser();
  ArgParser sub() => ArgParser()
    ..addOption('out', help: 'Evidence file to write.')
    ..addFlag('help', abbr: 'h', negatable: false);
  parser
    ..addCommand(
      'keys',
      sub()
        ..addOption('bytes', help: 'Replay a recording instead of reading.')
        ..addOption('record', help: 'Save the bytes that arrived.')
        ..addOption(
          'platform',
          allowed: ['windows', 'posix'],
          help: 'Newline rule for a replay; default: this platform.',
        )
        ..addFlag(
          'pty',
          defaultsTo: Platform.isLinux,
          help: 'Run the Linux PTY checks.',
        ),
    )
    ..addCommand(
      'paste',
      sub()
        ..addOption('bytes', help: 'Replay raw input instead of reading.')
        ..addOption('record', help: 'Save the bytes that arrived.')
        ..addOption('fixture', defaultsTo: pasteFixture),
    )
    ..addCommand('binding', sub())
    // The Linux PTY checks alone: they drive their own pseudo-terminal, so
    // they need no keyboard and no particular terminal window.
    ..addCommand('pty', sub())
    ..addCommand(
      'render',
      sub()
        ..addOption('workloads', help: 'Comma-separated workload ids.')
        ..addOption(
          'renderer',
          allowed: ['lazy-list', 'one-pass'],
          defaultsTo: 'lazy-list',
          help: 'The transcript renderer to measure (D6).',
        ),
    )
    ..addCommand('binding-child')
    ..addCommand('pty-child', ArgParser()..addFlag('error'))
    ..addFlag('help', abbr: 'h', negatable: false);
  return parser;
}

/// Runs the probe with [args]; returns the exit status.
Future<int> runProbe(List<String> args) async {
  final parser = _parser();
  final ArgResults parsed;
  try {
    parsed = parser.parse(args);
  } on FormatException catch (e) {
    stderr.writeln('${e.message}\n\n${_usage(parser)}');
    return 64;
  }
  final command = parsed.command;
  if (command == null || parsed.flag('help')) {
    stdout.writeln(_usage(parser));
    return command == null && !parsed.flag('help') ? 64 : 0;
  }
  if (command.options.contains('help') && command.flag('help')) {
    stdout.writeln(command.name);
    stdout.writeln(_parser().commands[command.name]!.usage);
    return 0;
  }
  switch (command.name) {
    case 'binding-child':
      return bindingChild();
    case 'pty-child':
      if (command.rest.length != 1) return 64;
      return ptyChild(command.rest.single, error: command.flag('error'));
  }
  if (command.rest.isNotEmpty) {
    stderr.writeln('unexpected arguments: ${command.rest.join(' ')}');
    return 64;
  }

  final Evidence evidence;
  switch (command.name) {
    case 'keys':
      evidence = await _keys(command);
    case 'paste':
      evidence = await _paste(command);
    case 'binding':
      evidence = Evidence('binding', source: 'terminal');
      final output = LoggedOutput();
      await runBinding(evidence, output);
    case 'pty':
      if (!Platform.isLinux) {
        stderr.writeln('pty runs on Linux only');
        return 64;
      }
      evidence = Evidence('pty', source: 'pseudo-terminal');
      await runPtyChecks(evidence);
    case 'render':
      evidence = Evidence(
        'render',
        source: 'synthetic workloads',
        renderer: command.option('renderer')!,
      );
      final only = command.option('workloads')?.split(',');
      await runRender(evidence, only: only, progress: stderr.writeln);
    default:
      return 64;
  }

  final out = command.option('out') ?? 'evidence/probe-${command.name}.json';
  File(out).parent.createSync(recursive: true);
  evidence.write(out);
  for (final c in evidence.checks) {
    stdout.writeln('${c.pass ? 'pass' : 'FAIL'}  ${c.name}');
  }
  if (evidence.source == 'terminal') {
    stdout.writeln(
      'terminal: ${terminalIdentity()['name']}, '
      'window ${evidence.columns}x${evidence.rows}',
    );
  }
  stdout.writeln('${evidence.passed ? 'pass' : 'FAIL'}: $out');
  return evidence.passed ? 0 : 1;
}

Future<Evidence> _keys(ArgResults command) async {
  final windows = switch (command.option('platform')) {
    'windows' => true,
    'posix' => false,
    _ => Platform.isWindows,
  };
  final bytesPath = command.option('bytes');
  if (bytesPath != null) {
    final text = File(bytesPath).readAsStringSync();
    final recording = (jsonDecode(text) as Map).cast<String, Object?>();
    final evidence = Evidence('keys', source: 'fixture')
      ..fixtures.add(Fixture(bytesPath, utf8.encode(text)))
      ..data['recording'] = {
        'synthetic': recording['synthetic'] == true,
        'terminal': recording['terminal'],
      };
    checkChords(evidence, collectRecorded(recording), windows: windows);
    return evidence;
  }

  final evidence = Evidence(
    'keys',
    source: 'terminal',
    columns: stdout.terminalColumns,
    rows: stdout.terminalLines,
  );
  final output = LoggedOutput();
  final input = await LiveInput.open(output);
  final List<ChordResult> results;
  try {
    results = await collectLive(input);
  } finally {
    await input.close();
  }
  if (command.option('record') case final record?) {
    File(record).writeAsStringSync(recordingOf(results));
  }
  checkChords(evidence, results, windows: windows);
  if (Platform.isLinux && command.flag('pty')) {
    await runPtyChecks(evidence);
  }
  return evidence;
}

Future<Evidence> _paste(ArgResults command) async {
  final fixturePath = command.option('fixture')!;
  final fixture = File(fixturePath).readAsBytesSync();
  final bytesPath = command.option('bytes');
  if (bytesPath != null) {
    final raw = File(bytesPath).readAsBytesSync();
    final evidence = Evidence('paste', source: 'fixture')
      ..fixtures.add(Fixture(fixturePath, fixture))
      ..fixtures.add(Fixture(bytesPath, raw));
    checkPaste(
      evidence,
      fixture: fixture,
      events: decodeRecorded(raw),
      rawBytes: raw,
      wroteOsc52: false,
    );
    return evidence;
  }

  final evidence = Evidence(
    'paste',
    source: 'terminal',
    columns: stdout.terminalColumns,
    rows: stdout.terminalLines,
  )..fixtures.add(Fixture(fixturePath, fixture));
  final output = LoggedOutput();
  final input = await LiveInput.open(output);
  final (List<InputEvent>, List<int>) result;
  try {
    result = await collectLivePaste(input);
  } finally {
    await input.close();
  }
  final (events, raw) = result;
  if (command.option('record') case final record?) {
    File(record).writeAsBytesSync(raw);
  }
  checkPaste(
    evidence,
    fixture: fixture,
    events: events,
    rawBytes: raw,
    wroteOsc52: output.wroteOsc52,
  );
  return evidence;
}

String _usage(ArgParser parser) =>
    'usage: dart run tool/tui_probe.dart '
    '<keys|paste|binding|render|pty> [options]\n'
    'Run a subcommand with --help for its options.';
