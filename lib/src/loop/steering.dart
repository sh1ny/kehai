/// Steers queued for the running exchange (design D12).
library;

import 'dart:async';
import 'dart:convert';

/// What [ExchangeDriver.steer] decided.
sealed class SteerOutcome {
  const SteerOutcome();
}

/// The steer was recorded `admitted` and waits for a step.
final class SteerAdmitted extends SteerOutcome {
  /// Creates the outcome.
  const SteerAdmitted();
}

/// The steer was recorded `failed` by its own admission: the exchange had
/// stopped when the admission reached the writer's queue head.
final class SteerDropped extends SteerOutcome {
  /// Creates the outcome with the recorded [reason].
  const SteerDropped(this.reason);

  /// The recorded reason, `dropped: stale exchange`.
  final String reason;
}

/// The id is recorded with the same content; nothing new was recorded.
final class SteerDuplicate extends SteerOutcome {
  /// Creates the outcome from the recorded request node.
  const SteerDuplicate(this.state, this.node);

  /// The recorded state.
  final String state;

  /// The recorded request node.
  final Map<String, Object?> node;
}

/// The id is recorded with different content.
final class SteerCollision extends SteerOutcome {
  /// Creates the outcome for [id].
  const SteerCollision(this.id);

  /// The colliding id.
  final String id;
}

/// The steer was refused before its reservation; nothing was recorded.
final class SteerRefused extends SteerOutcome {
  /// Creates the outcome with the user-facing [message].
  const SteerRefused(this.message);

  /// Why the steer was refused, such as `idle: no exchange is running`.
  final String message;
}

/// One steer of a [SteerQueue]: reserved until its admission settles, then
/// admitted until a step lists it or it is dropped.
final class SteerEntry {
  SteerEntry._(this.id, this.text, this.order)
    : bytes = utf8.encode(text).length;

  /// The steer's request id.
  final String id;

  /// The steer's text.
  final String text;

  /// The exchange's allocation number of this steer.
  final int order;

  /// The UTF-8 size of [text].
  final int bytes;

  /// Whether the admission was recorded; false while it is reserved.
  bool admitted = false;
}

/// The steers of one running exchange, in order.
final class SteerQueue {
  /// Creates the queue of exchange [exchange] started by request [request].
  SteerQueue(this.exchange, this.request);

  /// At most this many steers wait per exchange, reservations included.
  static const maxEntries = 16;

  /// At most this many UTF-8 bytes of steer text wait per exchange.
  static const maxBytes = 512 * 1024;

  /// The exchange key.
  final String exchange;

  /// The id of the submit that started the exchange.
  final String request;

  /// Whether the exchange is closed to steers.
  bool closed = false;

  int _order = 0;
  final List<SteerEntry> _entries = [];
  Completer<void>? _changed;

  /// Whether any entry still waits for its admission.
  bool get hasReserved => _entries.any((e) => !e.admitted);

  /// The admitted entries, in order.
  List<SteerEntry> get admitted => [
    for (final e in _entries)
      if (e.admitted) e,
  ];

  /// Why a new steer of [text] cannot be reserved, or null.
  String? refusal(String text) {
    if (_entries.length >= maxEntries) return 'too many queued steers';
    final bytes = _entries.fold<int>(0, (sum, e) => sum + e.bytes);
    if (bytes + utf8.encode(text).length > maxBytes) {
      return 'steers too large for one step (limit 512 KiB)';
    }
    return null;
  }

  /// Reserves the next order for steer [id] of [text].
  SteerEntry reserve(String id, String text) {
    final entry = SteerEntry._(id, text, ++_order);
    _entries.add(entry);
    return entry;
  }

  /// Marks [entry] admitted.
  void admit(SteerEntry entry) {
    entry.admitted = true;
    _notify();
  }

  /// Removes [entries] from the queue.
  void removeAll(Iterable<SteerEntry> entries) {
    final gone = entries.toSet();
    _entries.removeWhere(gone.contains);
    _notify();
  }

  /// Completes once no entry is reserved.
  Future<void> settled() async {
    while (hasReserved) {
      await (_changed ??= Completer<void>()).future;
    }
  }

  void _notify() {
    final changed = _changed;
    _changed = null;
    changed?.complete();
  }
}
