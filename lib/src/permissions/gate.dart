/// The permission gate (design D13).
///
/// Order, after argument validation and the hooks: credential refusal,
/// built-in read-only allowlist, user rules, `--yolo`, then the prompt. The
/// refusal comes first among the allowing steps, so neither a rule nor yolo
/// exposes a credential file. Every decision is returned as the `permission`
/// record the runtime merges into the call node before the call runs.
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import '../config/user_config.dart';
import '../provider/provider.dart';
import '../shell/direct_exec.dart';
import '../shell/proof.dart';
import '../tools/ask.dart';
import '../tools/edit.dart';
import '../tools/tool.dart';
import 'credentials.dart';
import 'grants.dart';
import 'workspace_paths.dart';

/// The reason a call is refused when it names a credential file.
const String credentialRefusal = 'credential files are not readable by tools';

/// The reason a call is refused when the path or directory it was approved
/// for now resolves somewhere else.
const String targetMovedRefusal =
    'the target moved after it was approved; ask again';

/// The reason a call is refused when the path or directory it names cannot
/// be resolved, so the prompt could not show where it acts.
const String unresolvedRefusal =
    'the path cannot be resolved (a dangling link, or .. after a missing '
    'directory); name it without either';

/// The tools whose `path` argument credential files are refused for.
const Set<String> _fileTools = {'read', 'edit', 'write', 'grep', 'find', 'ls'};

/// The tools that read inside the workspace without a prompt.
const Set<String> _readTools = {'read', 'grep', 'find', 'ls'};

/// Decides whether each call may run.
///
/// The gate holds no state besides its inputs; a user rule applies only
/// because it is in [config], which the engine reads from the Kehai home.
final class PermissionGate implements CallStage {
  /// Creates the gate.
  PermissionGate({
    required this.workspace,
    required this.kehaiHome,
    required this.prompts,
    this.config = const UserConfig(),
    this.yolo = false,
    this.posixShell = false,
    this.environment,
    SessionGrants? grants,
  }) : grants = grants ?? SessionGrants();

  /// The engine run's session grants.
  final SessionGrants grants;

  /// The workspace root.
  final Directory workspace;

  /// The Kehai home, where the credential files live.
  final Directory kehaiHome;

  /// The answerer channel permission prompts go through.
  final PromptChannel prompts;

  /// The user configuration: the only source of allow rules.
  final UserConfig config;

  /// Whether calls that are not autoapproved run without a prompt.
  final bool yolo;

  /// Whether `bash` runs under a POSIX shell. A command is proven read-only,
  /// and an argv rule matches, only then; PowerShell is never proven.
  final bool posixShell;

  /// The environment whose `PATH` resolves the program of an autoapproved
  /// command; defaults to the process environment.
  final Map<String, String>? environment;

  @override
  Future<StageOutcome> check(StageCall call, CancelToken cancel) async {
    final root = realPath(workspace.path);
    if (_touchesCredential(call)) {
      return const StageOutcome.deny(
        credentialRefusal,
        record: {'decision': 'deny', 'by': 'builtin', 'rule': 'credential'},
      );
    }
    final builtin = root == null ? null : _builtin(call, root);
    if (builtin != null) return StageOutcome.proceed(record: builtin);
    final rule = _userRule(call);
    if (rule != null) {
      return StageOutcome.proceed(
        record: {'decision': 'allow', 'by': 'user', 'rule': rule},
      );
    }
    if (yolo) {
      return const StageOutcome.proceed(
        record: {'decision': 'allow', 'by': 'yolo'},
      );
    }
    // A grant applies only where a prompt would open.
    final covered = root == null ? null : _covered(call, root);
    if (covered != null) return covered;
    return _ask(call, cancel);
  }

  /// The program and directory a `bash` call would run with when it can
  /// carry a session grant (design D9): a POSIX shell, one simple command
  /// whose program word names no path and resolves through `PATH` outside
  /// the workspace, and a working directory inside the workspace.
  _Command? _command(StageCall call, String root) {
    final command = call.input['command'];
    if (call.tool != 'bash' || !posixShell || command is! String) return null;
    final words = tokenizeWords(command);
    if (words == null) return null;
    final name = words.first.text;
    if (name.contains('/') || name.contains(r'\')) return null;
    final candidate = resolveProgram(
      name,
      workspaceRoot: root,
      environment: environment ?? Platform.environment,
    );
    final program = candidate == null ? null : realPath(candidate);
    final directory = _target(call);
    if (program == null || directory == null || !isInside(root, directory)) {
      return null;
    }
    return _Command(words, program, directory);
  }

  /// The resolved path a file tool call can carry a session grant on.
  String? _filePath(StageCall call) =>
      _fileTools.contains(call.tool) ? _target(call) : null;

  /// The outcome of a call an installed grant covers, or null.
  StageOutcome? _covered(StageCall call, String root) {
    final SessionGrant? grant;
    final String target;
    CheckedStart? start;
    if (call.tool == 'bash') {
      final command = _command(call, root);
      if (command == null) return null;
      grant = grants.matchCommand(
        command.argv,
        command.program,
        command.directory,
      );
      target = command.directory;
      start = command.start;
    } else {
      final path = _filePath(call);
      if (path == null) return null;
      grant = grants.matchPath(call.tool, path);
      target = path;
    }
    if (grant == null) return null;
    return StageOutcome.proceed(
      record: {
        'decision': 'allow',
        'by': 'session',
        'grant': grant.toCoveredJson(),
        'target': target,
      },
      grant: GrantTicket(
        table: grants,
        generation: grants.generation,
        start: start,
      ),
    );
  }

  /// The paths the call names, for the file tools; `null` for other tools.
  List<String>? _pathsOf(StageCall call) {
    if (!_fileTools.contains(call.tool)) return null;
    return [
      switch (call.input['path']) {
        final String s => s,
        _ => '.',
      },
    ];
  }

  String _resolve(String path) => p.join(workspace.absolute.path, path);

  bool _touchesCredential(StageCall call) {
    final paths = _pathsOf(call);
    if (paths == null) return false;
    return paths.any((path) => isCredentialTarget(_resolve(path), kehaiHome));
  }

  Map<String, Object?>? _builtin(StageCall call, String root) {
    const allow = {'decision': 'allow', 'by': 'builtin'};
    switch (call.tool) {
      case final tool when _readTools.contains(tool):
        for (final path in _pathsOf(call)!) {
          final real = realPath(_resolve(path));
          if (real == null || !isInside(root, real)) return null;
        }
        return allow;
      case 'read_more' || 'search_result' || 'ask' || 'skill':
        return allow;
      case 'job':
        final action = call.input['action'];
        return action == 'status' || action == 'output' ? allow : null;
      case 'bash':
        final proven = _proven(call, root);
        return proven == null ? null : {...allow, 'rule': proven.program};
      default:
        return null;
    }
  }

  ProvenCommand? _proven(StageCall call, String root) {
    final command = call.input['command'];
    if (!posixShell || command is! String) return null;
    final cwd = call.input['cwd'];
    final proven = proveReadOnly(
      command,
      workspaceRoot: root,
      cwd: cwd is String ? cwd : null,
    );
    // An autoapproved command runs directly; one whose program does not
    // resolve outside the workspace goes to the prompt instead.
    return proven != null && _resolves(proven.program, root) ? proven : null;
  }

  bool _resolves(String program, String? root) =>
      root != null &&
      resolveProgram(
            program,
            workspaceRoot: root,
            environment: environment ?? Platform.environment,
          ) !=
          null;

  /// The label of the first user rule that allows [call], or null.
  String? _userRule(StageCall call) {
    for (final rule in config.allow) {
      if (rule.tool != call.tool) continue;
      if (rule.tool != 'bash') {
        if (rule.argv == null) return rule.label;
        continue;
      }
      // A bash rule, with or without an argv prefix, matches only a simple
      // command whose program resolves outside the workspace.
      final prefix = rule.argv ?? const <String>[];
      if (!posixShell) continue;
      final command = call.input['command'];
      final argv = command is String ? tokenizeSimple(command) : null;
      if (argv == null || argv.length < prefix.length) continue;
      var matches = true;
      for (var i = 0; i < prefix.length; i++) {
        matches &= argv[i] == prefix[i];
      }
      if (matches && _resolves(argv.first, realPath(workspace.path))) {
        return rule.label;
      }
    }
    return null;
  }

  /// What [call] names as the place it acts: a file tool's `path`, or the
  /// directory a `bash` command runs in; null for other tools.
  String? _named(StageCall call) => switch (call.tool) {
    'bash' => switch (call.input['cwd']) {
      final String cwd => cwd,
      _ => '.',
    },
    final tool when _fileTools.contains(tool) => switch (call.input['path']) {
      final String path => path,
      _ => null,
    },
    _ => null,
  };

  /// Where [call] acts: the real path [_named] resolves to; null for other
  /// tools, or when it cannot be resolved.
  String? _target(StageCall call) {
    final named = _named(call);
    return named == null ? null : realPath(_resolve(named));
  }

  static bool _sameTarget(String? a, String? b) =>
      a == null ? b == null : b != null && p.equals(a, b);

  /// The input the prompt shows for [call]: its own input, plus, when
  /// [target] is somewhere other than the call names (through a link, or out
  /// of the workspace), that `target` and whether it is `outside` the
  /// workspace. The tool opens, or the command runs in, that target, so the
  /// user judges it rather than the name.
  Map<String, Object?> _promptInput(StageCall call, String? target) {
    final named = _named(call);
    final root = realPath(workspace.path);
    if (named == null || root == null || target == null) return call.input;
    final inside = isInside(root, target);
    if (inside &&
        p.equals(p.relative(target, from: root), p.normalize(named))) {
      return call.input;
    }
    return {
      ...call.input,
      'target': inside ? p.relative(target, from: root) : target,
      'outside': !inside,
    };
  }

  /// The bytes of the file at [target] when `edit` could work on it: a file
  /// of at most [maxEditBytes]; null otherwise.
  static Future<Uint8List?> _editable(String target) async {
    try {
      final file = File(target);
      if (file.statSync().type != FileSystemEntityType.file) return null;
      if (await file.length() > maxEditBytes) return null;
      final bytes = await file.readAsBytes();
      return bytes.length > maxEditBytes ? null : bytes;
    } on FileSystemException {
      return null;
    }
  }

  /// The `old` entries of an edit's [ops] against [bytes] (design D1), or
  /// null when [bytes] are not UTF-8 or two removed ranges overlap.
  static List<List<String>?>? _oldLines(Uint8List bytes, Object? ops) {
    if (ops is! List<Object?>) return null;
    final ranges = [
      for (final op in ops)
        if (op
            case {
              'op': 'replace' || 'delete',
              'start': final int start,
              'end': final int end,
            }
            when start <= end)
          (start, end)
        else
          null,
    ];
    final sorted = ranges.nonNulls.toList()
      ..sort((a, b) => a.$1.compareTo(b.$1));
    for (var i = 1; i < sorted.length; i++) {
      if (sorted[i].$1 <= sorted[i - 1].$2) return null;
    }
    return linesIn(bytes, ranges);
  }

  Future<StageOutcome> _ask(StageCall call, CancelToken cancel) async {
    if (!prompts.hasAnswerer) {
      return const StageOutcome.deny(
        'no user attached',
        record: {'decision': 'deny', 'by': 'headless'},
      );
    }
    final target = _target(call);
    // A path that cannot be resolved yet (a dangling link, or `..` after a
    // missing part) can land anywhere once the tool creates what is missing,
    // so the prompt could not show where it acts.
    if (target == null && _named(call) != null) {
      return const StageOutcome.deny(
        unresolvedRefusal,
        record: {'decision': 'deny', 'by': 'builtin', 'rule': 'unresolved'},
      );
    }
    // An edit shows the lines it removes, and its approval holds only for
    // the bytes they were read from.
    final shown = call.tool == 'edit' && target != null
        ? await _editable(target)
        : null;
    final old = shown == null ? null : _oldLines(shown, call.input['ops']);
    final root = realPath(workspace.path);
    final command = root == null ? null : _command(call, root);
    final path = command == null && call.tool != 'bash'
        ? _filePath(call)
        : null;
    final full = grants.isFull;
    final Map<String, Object?>? offer = command != null
        ? {
            'kind': 'prefix',
            'argv': command.argv,
            'proposed': command.proposed,
            'program': command.program,
            'directory': command.directory,
            if (full) 'table': 'full',
          }
        : path != null
        ? {
            'kind': 'path',
            'tool': call.tool,
            'path': path,
            if (full) 'table': 'full',
          }
        : null;
    final reply = await prompts.openChecked(
      PromptItem(
        key: call.callKey,
        kind: PromptKind.permission,
        tool: call.tool,
        input: {..._promptInput(call, target), 'old': ?old},
        grant: offer,
      ),
      cancel,
      choices: offer == null
          ? const ['allow', 'deny']
          : const ['allow', 'allow-session', 'deny'],
      check: (text, prefix) {
        if (text != 'allow-session') {
          return prefix == null ? null : 'prefix goes only with allow-session';
        }
        if (command == null) {
          return prefix == null ? null : 'a path grant takes no prefix';
        }
        final low = command.proposed;
        final high = command.argv.length;
        if (prefix == null || prefix < low || prefix > high) {
          return low == high
              ? 'prefix must be $low words'
              : 'prefix must be $low-$high words';
        }
        return null;
      },
    );
    final answer = reply?.text;
    if (answer == 'allow-session' && command != null) {
      // The user approved the program and directory the prompt showed.
      if (!_sameTarget(command.directory, _target(call))) {
        return const StageOutcome.deny(
          directoryChangedRefusal,
          record: {
            'decision': 'deny',
            'by': 'answer',
            'answer': 'allow-session',
            'reason': directoryChangedRefusal,
          },
        );
      }
      final now = _command(call, root!);
      if (now == null || !p.equals(now.program, command.program)) {
        return const StageOutcome.deny(
          programChangedRefusal,
          record: {
            'decision': 'deny',
            'by': 'answer',
            'answer': 'allow-session',
            'reason': programChangedRefusal,
          },
        );
      }
    }
    // Earlier calls may have run while the prompt was open; the user approved
    // the target shown, so a call that now lands elsewhere is refused. The
    // record carries the target, and the tool refuses one that moves later.
    final now = _target(call);
    if ((answer == 'allow' || answer == 'allow-session') &&
        !_sameTarget(target, now)) {
      return const StageOutcome.deny(
        targetMovedRefusal,
        record: {'decision': 'deny', 'by': 'builtin', 'rule': 'target moved'},
      );
    }
    final sha = shown != null && old != null
        ? sha256.convert(shown).toString()
        : null;
    if (answer == 'allow-session') {
      return _granting(call, root!, command, path, target, sha, reply!.prefix);
    }
    return switch (answer) {
      'allow' => StageOutcome.proceed(
        record: {
          'decision': 'allow',
          'by': 'answer',
          'target': ?target,
          'sha256': ?sha,
        },
      ),
      'deny' => const StageOutcome.deny(
        'denied by the user',
        record: {'decision': 'deny', 'by': 'answer'},
      ),
      _ => const StageOutcome.deny('cancelled'),
    };
  }

  /// The granting decision of an `allow-session` answer: a reserved slot
  /// and a `scope: session` record, or, with the table full, `scope: once`.
  /// A `bash` call runs through the checked direct start either way.
  StageOutcome _granting(
    StageCall call,
    String root,
    _Command? command,
    String? path,
    String? target,
    String? sha,
    int? prefix,
  ) {
    final reservation = grants.reserve(
      (id) => command != null
          ? PrefixGrant(
              id: id,
              call: call.callKey,
              exact: prefix! == command.argv.length,
              words: command.argv.take(prefix).toList(),
              program: command.program,
              root: root,
            )
          : PathGrant(id: id, call: call.callKey, tool: call.tool, path: path!),
    );
    return StageOutcome.proceed(
      record: {
        'decision': 'allow',
        'by': 'answer',
        if (reservation != null) ...{
          'scope': 'session',
          'grant': reservation.grant.toJson(),
        } else ...{
          'scope': 'once',
          'reason': grantTableFullReason,
        },
        'target': ?target,
        'sha256': ?sha,
      },
      grant: GrantTicket(
        table: grants,
        generation: reservation?.generation ?? grants.generation,
        reservation: reservation,
        start: command?.start,
      ),
    );
  }
}

/// A `bash` command that can carry a session grant: its words, the
/// canonical program and the canonical working directory.
final class _Command {
  _Command(List<ShellWord> words, this.program, this.directory)
    : argv = [for (final w in words) w.text],
      proposed = _proposal(words);

  final List<String> argv;
  final String program;
  final String directory;

  /// The proposed prefix length (design D9): the program and up to two
  /// following words that are unquoted and match `^[a-z][a-z0-9_-]*$`, or
  /// the whole argv when none is.
  final int proposed;

  CheckedStart get start =>
      CheckedStart(argv: argv, program: program, directory: directory);

  static final RegExp _subcommand = RegExp(r'^[a-z][a-z0-9_-]*$');

  static int _proposal(List<ShellWord> words) {
    var taken = 0;
    for (final word in words.skip(1)) {
      if (taken == 2 || word.quoted || !_subcommand.hasMatch(word.text)) {
        break;
      }
      taken++;
    }
    return taken == 0 ? words.length : 1 + taken;
  }
}
