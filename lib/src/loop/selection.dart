/// Live model and effort selection (design D11).
library;

/// The model and effort one exchange runs with: copied from the
/// [EngineSelection] when the exchange is admitted, and read by every step,
/// retry, tool context and child launch of that exchange.
typedef ExchangeSelection = ({String model, String? effort});

/// The engine's current model and effort, set at startup and changed only by
/// `select`.
final class EngineSelection {
  /// Creates the startup selection.
  EngineSelection({required this.model, this.effort});

  /// The model the next exchange admitted runs with.
  String model;

  /// The effort the next exchange admitted runs with, or null for the
  /// provider default.
  String? effort;

  /// Raised by every accepted `select`; statuses name the counter they were
  /// computed for.
  int selection = 0;

  /// The copy an exchange takes at admission.
  ExchangeSelection get snapshot => (model: model, effort: effort);
}

/// The outcome of `select`.
sealed class SelectOutcome {
  const SelectOutcome();
}

/// The selection was changed; [snapshot] and [selection] describe it.
final class SelectAccepted extends SelectOutcome {
  /// Creates an accepted outcome.
  const SelectAccepted(this.snapshot, this.selection);

  /// The resulting model and effort.
  final ExchangeSelection snapshot;

  /// The raised selection counter.
  final int selection;
}

/// The selection was refused with [message] and left unchanged.
final class SelectRefused extends SelectOutcome {
  /// Creates a refusal.
  const SelectRefused(this.message);

  /// The refusal sent to the client.
  final String message;
}
