/// Which newline keys the composer names, from the terminal the client
/// identified at start (design D1, gate G2).
library;

/// A key that inserts a newline in the composer and can be named in hints.
enum NewlineKey {
  /// Shift+Enter.
  shiftEnter('Shift+Enter'),

  /// Ctrl+J.
  ctrlJ('Ctrl+J');

  const NewlineKey(this.label);

  /// The key as hints name it.
  final String label;
}

/// A terminal the client can identify.
enum QualifiedTerminal { windowsTerminal, conhost, gnomeTerminal }

/// The newline keys gate G2 recorded as arriving distinct from Enter, per
/// terminal.
const qualifiedNewlineKeys = <QualifiedTerminal, Set<NewlineKey>>{
  QualifiedTerminal.windowsTerminal: {NewlineKey.shiftEnter, NewlineKey.ctrlJ},
  QualifiedTerminal.conhost: {NewlineKey.shiftEnter, NewlineKey.ctrlJ},
  // GNOME Terminal sends a plain carriage return for Shift+Enter.
  QualifiedTerminal.gnomeTerminal: {NewlineKey.ctrlJ},
};

/// The terminal [environment] names: Windows Terminal by `WT_SESSION`,
/// GNOME Terminal by `VTE_VERSION`, and conhost as a Windows console with
/// neither; null when none applies.
QualifiedTerminal? identifyTerminal(
  Map<String, String> environment, {
  required bool windowsConsole,
}) {
  if ((environment['WT_SESSION'] ?? '').isNotEmpty) {
    return QualifiedTerminal.windowsTerminal;
  }
  if ((environment['VTE_VERSION'] ?? '').isNotEmpty) {
    return QualifiedTerminal.gnomeTerminal;
  }
  return windowsConsole ? QualifiedTerminal.conhost : null;
}

/// The hint text for [keys]: `Shift+Enter or Ctrl+J newline`,
/// `Shift+Enter newline` or `Ctrl+J newline`.
String newlineHint(Set<NewlineKey> keys) {
  final names = [
    for (final key in NewlineKey.values)
      if (keys.contains(key)) key.label,
  ];
  return '${names.join(' or ')} newline';
}
