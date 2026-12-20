/// The routes a copy can take to the system clipboard (design D15), as
/// interfaces the copier drives and tests fake.
library;

/// A launched clipboard helper such as `xclip` or `wl-copy`.
abstract interface class HelperProcess {
  /// Writes [bytes] to the helper's standard input; completes once the
  /// output accepted them and fails when it cannot.
  Future<void> write(List<int> bytes);

  /// Closes the helper's standard input.
  Future<void> close();

  /// The launched process's exit status.
  Future<int> get exitCode;

  /// Kills the launched process; false when the kill failed.
  bool kill();
}

/// The Win32 clipboard calls one copy makes, each reporting success.
abstract interface class Win32Clipboard {
  /// `GetCurrentThreadId`.
  int currentThread();

  /// `CreateWindowExW` with the `HWND_MESSAGE` parent; 0 when it failed.
  int createWindow();

  /// `OpenClipboard` with owner [window].
  bool open(int window);

  /// `EmptyClipboard`.
  bool empty();

  /// `SetClipboardData` with [text] as `CF_UNICODETEXT`.
  bool setText(String text);

  /// `CloseClipboard`.
  bool close();

  /// `DestroyWindow`; a failure is ignored.
  void destroyWindow(int window);
}

/// The terminal output an OSC 52 copy writes to.
abstract interface class ClipboardOutput {
  /// Writes [sequence]; completes once the whole of it was written and
  /// fails when the output reports a failure, however much it took.
  Future<void> write(String sequence);

  /// The recovery write: `CAN`, `ESC \`, the rendering baseline and a full
  /// repaint, as one write.
  Future<void> recover();

  /// Resumes rendering with a full repaint.
  void repaint();
}

/// How the client reaches the clipboard.
sealed class ClipboardRoute {
  const ClipboardRoute();

  /// The most UTF-8 bytes the route takes.
  int get limitBytes => 4 << 20;
}

/// No route: copy shows the copy-unavailable notice.
final class NoClipboard extends ClipboardRoute {
  const NoClipboard();
}

/// A helper started per copy and given the text on standard input.
final class HelperClipboard extends ClipboardRoute {
  const HelperClipboard(this.name, this.start, {this.qualified = true});

  /// The helper's name, as notices show it.
  final String name;

  /// Starts the helper.
  final Future<HelperProcess> Function() start;

  /// Whether G2 qualified the route: no earlier copy's provider can take
  /// the selection after a newer copy on it.
  final bool qualified;
}

/// The Win32 clipboard.
final class WindowsClipboard extends ClipboardRoute {
  const WindowsClipboard(this.api);

  final Win32Clipboard api;
}

/// OSC 52 written to the terminal output.
final class Osc52Clipboard extends ClipboardRoute {
  const Osc52Clipboard(this.output);

  final ClipboardOutput output;

  @override
  int get limitBytes => 1 << 20;
}
