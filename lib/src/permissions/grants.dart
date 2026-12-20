/// Session grants: run-local allows given by `allow-session` answers (design
/// D9).
///
/// A grant lives only in the engine run's memory, so a restart or resume asks
/// again, and a committed rewind clears every grant. The gate reserves a slot
/// as it picks the granting record; the tool runtime owns the reservation from
/// then on and installs the grant when the call's `running` record commits,
/// or releases the slot when it does not.
library;

import 'package:path/path.dart' as p;

/// The most grants one engine run holds, reservations counted.
const int maxSessionGrants = 256;

/// The reason recorded when an `allow-session` answer found no free slot.
const String grantTableFullReason = 'grant table full';

/// The notice the client shows for an answer that found no free slot.
const String grantTableFullNotice = 'grant table full: allowed once';

/// The reason a call is refused when its grant decision is older than a
/// committed rewind.
const String grantRevokedReason = 'grant revoked by rewind';

/// The reason recorded when a granting call was cancelled before its record.
const String grantCancelledReason = 'cancelled before the grant was recorded';

/// The refusal when a granted program resolves elsewhere than approved.
const String programChangedRefusal = 'program changed since approval';

/// The refusal when a granted working directory resolves elsewhere than
/// approved, or has left the workspace.
const String directoryChangedRefusal = 'directory changed since approval';

/// One installed grant.
sealed class SessionGrant {
  const SessionGrant(this.id, this.call);

  /// The run-local id, `g-<n>`.
  final String id;

  /// The key of the granting call.
  final String call;

  /// The grant's fields as the granting record holds them: `{id, kind, …}`.
  Map<String, Object?> toJson();

  /// The grant as a covered call's record holds it: every field of the
  /// granting record's grant plus the granting call's key.
  Map<String, Object?> toCoveredJson() => {...toJson(), 'call': call};
}

/// A grant over a word prefix (or the exact argv) of a simple command.
final class PrefixGrant extends SessionGrant {
  /// Creates the grant.
  PrefixGrant({
    required String id,
    required String call,
    required this.exact,
    required List<String> words,
    required this.program,
    required this.root,
  }) : words = List.unmodifiable(words),
       super(id, call);

  /// Whether it covers only the identical argv.
  final bool exact;

  /// The granted words, the program first.
  final List<String> words;

  /// The canonical path of the program.
  final String program;

  /// The workspace root the grant holds in.
  final String root;

  @override
  Map<String, Object?> toJson() => {
    'id': id,
    'kind': 'prefix',
    'match': exact ? 'exact' : 'prefix',
    'prefix': words,
    'program': program,
    'root': root,
  };

  /// Whether this grant covers [argv], run by the canonical [program] in the
  /// canonical directory [directory].
  bool covers(List<String> argv, String program, String directory) {
    if (!p.equals(program, this.program)) return false;
    if (!(p.equals(directory, root) || p.isWithin(root, directory))) {
      return false;
    }
    if (exact ? argv.length != words.length : argv.length < words.length) {
      return false;
    }
    for (var i = 0; i < words.length; i++) {
      if (argv[i] != words[i]) return false;
    }
    return true;
  }
}

/// A grant over one file tool on one resolved path.
final class PathGrant extends SessionGrant {
  /// Creates the grant.
  const PathGrant({
    required String id,
    required String call,
    required this.tool,
    required this.path,
  }) : super(id, call);

  /// The tool.
  final String tool;

  /// The resolved real path.
  final String path;

  @override
  Map<String, Object?> toJson() => {
    'id': id,
    'kind': 'path',
    'tool': tool,
    'path': path,
  };
}

/// A reserved slot in the grant table, owned by the call that will install
/// it or release it.
final class GrantReservation {
  GrantReservation._(this._table, this.generation, this.grant);

  final SessionGrants _table;

  /// The generation the reservation was made in.
  final int generation;

  /// The grant to install when the granting record commits.
  final SessionGrant grant;

  bool _settled = false;

  /// Whether the reservation was installed or released.
  bool get settled => _settled;

  /// Frees the slot; a no-op once settled.
  void release() {
    if (_settled) return;
    _settled = true;
    _table._reserved--;
  }

  /// Turns the reservation into an installed grant; when the table's
  /// generation moved on since the reservation, the slot is freed and
  /// nothing is installed. A no-op once settled. Returns whether it
  /// installed.
  bool install() {
    if (_settled) return false;
    _settled = true;
    _table._reserved--;
    if (_table.generation != generation) return false;
    _table._installed.add(grant);
    return true;
  }
}

/// The grant table of one engine run.
final class SessionGrants {
  /// Creates an empty table.
  SessionGrants();

  final List<SessionGrant> _installed = [];
  int _reserved = 0;
  int _nextId = 1;
  int _generation = 0;

  /// The run-local generation; each committed rewind raises it.
  int get generation => _generation;

  /// The installed grants.
  List<SessionGrant> get installed => List.unmodifiable(_installed);

  /// The outstanding reservations.
  int get reserved => _reserved;

  /// Whether no slot is free, reservations counted.
  bool get isFull => _installed.length + _reserved >= maxSessionGrants;

  /// Reserves a slot for the grant [build] makes from a fresh id, or returns
  /// null when the table is full.
  GrantReservation? reserve(SessionGrant Function(String id) build) {
    if (isFull) return null;
    _reserved++;
    return GrantReservation._(this, _generation, build('g-${_nextId++}'));
  }

  /// Clears every grant and raises the generation: a rewind committed.
  void revoke() {
    _installed.clear();
    _generation++;
  }

  /// The first installed prefix grant covering [argv].
  PrefixGrant? matchCommand(
    List<String> argv,
    String program,
    String directory,
  ) {
    for (final grant in _installed) {
      if (grant is PrefixGrant && grant.covers(argv, program, directory)) {
        return grant;
      }
    }
    return null;
  }

  /// The installed path grant for [tool] on the resolved [path].
  PathGrant? matchPath(String tool, String path) {
    for (final grant in _installed) {
      if (grant is PathGrant &&
          grant.tool == tool &&
          p.equals(grant.path, path)) {
        return grant;
      }
    }
    return null;
  }
}

/// The checked direct start of a `bash` call allowed by a grant or an
/// `allow-session` answer: the argv and the canonical program and directory
/// the decision checked.
final class CheckedStart {
  /// Creates the start.
  const CheckedStart({
    required this.argv,
    required this.program,
    required this.directory,
  });

  /// The tokenized argv.
  final List<String> argv;

  /// The canonical path of the program.
  final String program;

  /// The canonical working directory.
  final String directory;
}

/// What the gate hands the runtime with a grant decision: the reservation
/// it now owns, or the generation a covered call was matched in, and the
/// checked direct start for `bash`.
final class GrantTicket {
  /// Creates the ticket.
  const GrantTicket({
    required this.table,
    required this.generation,
    this.reservation,
    this.start,
  });

  /// The table the decision was made against.
  final SessionGrants table;

  /// Whether the table's generation moved on since the decision: a rewind
  /// committed in between.
  bool get revoked => table.generation != generation;

  /// The generation the decision was made in.
  final int generation;

  /// The reservation of a granting call, or null.
  final GrantReservation? reservation;

  /// The checked direct start, for `bash`.
  final CheckedStart? start;
}
