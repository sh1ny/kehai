/// The evidence file every probe subcommand writes (design D17).
library;

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

/// The schema version of the evidence file.
const evidenceSchema = 1;

/// One named check with its result.
final class Check {
  Check(this.name, {required this.pass, this.detail});

  final String name;
  final bool pass;
  final Object? detail;

  Map<String, Object?> toJson() => {
    'name': name,
    'result': pass ? 'pass' : 'fail',
    if (detail != null) 'detail': detail,
  };
}

/// A fixture the workload used, by name and SHA-256.
final class Fixture {
  Fixture(this.name, List<int> bytes) : sha256 = '${sha256Of(bytes)}';

  final String name;
  final String sha256;

  Map<String, Object?> toJson() => {'name': name, 'sha256': sha256};
}

Digest sha256Of(List<int> bytes) => sha256.convert(bytes);

/// Collects checks and writes the evidence file.
final class Evidence {
  Evidence(
    this.probe, {
    required this.source,
    this.renderer = 'lazy-list',
    this.columns,
    this.rows,
  });

  /// The subcommand: keys, paste, binding or render.
  final String probe;

  /// Where the input came from: `terminal` or `fixture`.
  final String source;

  /// The renderer the frames went through.
  final String renderer;

  int? columns;
  int? rows;
  final fixtures = <Fixture>[];
  final checks = <Check>[];
  final data = <String, Object?>{};

  bool get passed => checks.isNotEmpty && checks.every((c) => c.pass);

  void check(String name, {required bool pass, Object? detail}) =>
      checks.add(Check(name, pass: pass, detail: detail));

  /// The full document.
  Map<String, Object?> toJson() => {
    'schema': evidenceSchema,
    'probe': probe,
    'source': source,
    'result': passed ? 'pass' : 'fail',
    'build': _build(),
    'pubspec_lock': _lockVersions(),
    'executable': _executable(),
    'renderer': renderer,
    'workload': {
      'fixtures': [for (final f in fixtures) f.toJson()],
    },
    'hardware': _hardware(),
    'os': {
      'name': Platform.operatingSystem,
      'version': Platform.operatingSystemVersion,
    },
    // The render probe writes to a null sink, so no terminal is involved.
    'terminal': probe == 'render'
        ? {'name': 'none (null sink)'}
        : terminalIdentity(),
    'window': {'columns': columns, 'rows': rows},
    'recorded_at': DateTime.now().toUtc().toIso8601String(),
    'checks': [for (final c in checks) c.toJson()],
    if (data.isNotEmpty) 'data': data,
  };

  /// Writes the evidence to [path] and returns the JSON text.
  String write(String path) {
    final text = '${const JsonEncoder.withIndent('  ').convert(toJson())}\n';
    File(path).writeAsStringSync(text);
    return text;
  }
}

const _revision = String.fromEnvironment('KEHAI_REVISION');
const _sourceDigest = String.fromEnvironment('KEHAI_SOURCE_SHA256');

/// SHA-256 over the client and probe sources and the pubspec files, by
/// path then content, so a build from uncommitted source is still pinned.
String sourceDigest([String root = '.']) {
  final files = <String>[
    for (final dir in ['lib', 'tool'])
      if (Directory('$root/$dir').existsSync())
        for (final e in Directory('$root/$dir').listSync(recursive: true))
          if (e is File && e.path.endsWith('.dart'))
            e.path.substring(root.length + 1).replaceAll(r'\', '/'),
    for (final f in ['pubspec.yaml', 'pubspec.lock'])
      if (File('$root/$f').existsSync()) f,
  ]..sort();
  final bytes = <int>[];
  for (final f in files) {
    bytes
      ..addAll(utf8.encode('$f\n'))
      ..addAll(sha256.convert(File('$root/$f').readAsBytesSync()).bytes);
  }
  return '${sha256.convert(bytes)}';
}

Map<String, Object?> _build() {
  final source = _sourceDigest.isNotEmpty
      ? {'source_sha256': _sourceDigest, 'source_from': 'define'}
      : {'source_sha256': sourceDigest(), 'source_from': 'working tree'};
  if (_revision.isNotEmpty) {
    return {'revision': _revision, 'from': 'define', ...source};
  }
  try {
    final head = Process.runSync('git', ['rev-parse', 'HEAD']);
    final dirty = Process.runSync('git', ['status', '--porcelain']);
    if (head.exitCode == 0) {
      return {
        'revision': '${head.stdout}'.trim(),
        'dirty': '${dirty.stdout}'.trim().isNotEmpty,
        'from': 'git',
        ...source,
      };
    }
  } on Object {
    // No git: the revision is unknown.
  }
  return {'revision': 'unknown', ...source};
}

/// The resolved versions in `pubspec.lock`, by package.
Map<String, String> _lockVersions() {
  final file = File('pubspec.lock');
  if (!file.existsSync()) return const {};
  final versions = <String, String>{};
  String? package;
  for (final line in file.readAsLinesSync()) {
    final name = RegExp(r'^  ([a-z0-9_]+):$').firstMatch(line);
    if (name != null) {
      package = name.group(1);
      continue;
    }
    final version = RegExp(r'^    version: "([^"]+)"$').firstMatch(line);
    if (version != null && package != null) {
      versions[package] = version.group(1)!;
    }
  }
  return versions;
}

Map<String, Object?> _executable() {
  final path = Platform.resolvedExecutable;
  final script = Platform.script.toFilePath();
  String? hash(String p) {
    try {
      return '${sha256Of(File(p).readAsBytesSync())}';
    } on Object {
      return null;
    }
  }

  return {
    'path': path,
    'sha256': hash(path),
    // Under `dart run` the executable is the VM; the script identifies the
    // probe.
    if (script != path) 'script': script,
    if (script != path) 'script_sha256': hash(script),
    'aot': !path.toLowerCase().contains(RegExp(r'[\\/]dart(\.exe)?$')),
  };
}

Map<String, Object?> _hardware() {
  String? cpu;
  try {
    if (Platform.isLinux) {
      final line = File('/proc/cpuinfo')
          .readAsLinesSync()
          .firstWhere((l) => l.startsWith('model name'), orElse: () => '');
      cpu = line.split(':').skip(1).join(':').trim();
    } else if (Platform.isWindows) {
      cpu = Platform.environment['PROCESSOR_IDENTIFIER'];
    }
  } on Object {
    cpu = null;
  }
  return {'cpu': cpu, 'logical_processors': Platform.numberOfProcessors};
}

/// The terminal and its version, as far as the environment says.
Map<String, Object?> terminalIdentity([Map<String, String>? environment]) {
  final env = environment ?? Platform.environment;
  String name;
  String? version;
  // VTE sets VTE_VERSION in the shell it starts. WT_SESSION is checked
  // after it: Windows Terminal passes it into WSL, and a GNOME Terminal
  // started from there inherits it.
  if (env['VTE_VERSION'] case final vte?) {
    name =
        env.containsKey('GNOME_TERMINAL_SCREEN') ||
            env.containsKey('GNOME_TERMINAL_SERVICE')
        ? 'GNOME Terminal'
        : 'VTE';
    version = vte;
  } else if (env.containsKey('WT_SESSION')) {
    name = 'Windows Terminal';
  } else if (env['TERM_PROGRAM'] case final program?) {
    name = program;
    version = env['TERM_PROGRAM_VERSION'];
  } else if (Platform.isWindows) {
    name = 'conhost';
  } else {
    name = 'unknown';
  }
  return {
    'name': name,
    'version': version,
    'term': env['TERM'],
    'wsl': ?env['WSL_DISTRO_NAME'],
    // Which identifying variables were set, so the evidence shows the
    // basis of the name.
    'markers': [
      for (final k in const [
        'GNOME_TERMINAL_SCREEN',
        'GNOME_TERMINAL_SERVICE',
        'TERM_PROGRAM',
        'VTE_VERSION',
        'WT_SESSION',
      ])
        if (env.containsKey(k)) k,
    ],
  };
}
