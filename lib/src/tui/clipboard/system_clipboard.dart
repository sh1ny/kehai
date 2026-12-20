/// The production clipboard routes: the Win32 clipboard on Windows, a
/// clipboard helper found on `PATH` elsewhere.
library;

import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:win32/win32.dart';

import 'clipboard_routes.dart';

/// The route for this platform: the Win32 clipboard on Windows, else a
/// helper found on `PATH` (`wl-copy` under Wayland, then `xclip`), else
/// none.
ClipboardRoute systemClipboardRoute({Map<String, String>? environment}) {
  if (Platform.isWindows) return const WindowsClipboard(SystemWin32Clipboard());
  final env = environment ?? Platform.environment;
  final candidates = [
    if (env['WAYLAND_DISPLAY']?.isNotEmpty ?? false)
      ('wl-copy', const <String>[]),
    if (env['DISPLAY']?.isNotEmpty ?? false)
      ('xclip', const ['-selection', 'clipboard']),
  ];
  for (final (name, arguments) in candidates) {
    final path = _onPath(name, env['PATH'] ?? '');
    if (path == null) continue;
    return HelperClipboard(
      name,
      () async => _SystemHelper(await Process.start(path, arguments)),
    );
  }
  return const NoClipboard();
}

String? _onPath(String name, String path) {
  for (final dir in path.split(':')) {
    if (dir.isEmpty) continue;
    final candidate = '$dir/$name';
    if (File(candidate).existsSync()) return candidate;
  }
  return null;
}

final class _SystemHelper implements HelperProcess {
  _SystemHelper(this._process) {
    // The helper's own output is not shown: it would land on the screen.
    _process.stdout.drain<void>().ignore();
    _process.stderr.drain<void>().ignore();
  }

  final Process _process;

  @override
  Future<void> write(List<int> bytes) async {
    _process.stdin.add(bytes);
    await _process.stdin.flush();
  }

  @override
  Future<void> close() => _process.stdin.close();

  @override
  Future<int> get exitCode => _process.exitCode;

  @override
  bool kill() => _process.kill(ProcessSignal.sigkill);
}

/// The Win32 clipboard through `user32` and `kernel32`.
final class SystemWin32Clipboard implements Win32Clipboard {
  const SystemWin32Clipboard();

  @override
  int currentThread() => GetCurrentThreadId();

  @override
  int createWindow() => using((arena) {
    final result = CreateWindowEx(
      WS_EX_LEFT,
      'STATIC'.toPcwstr(allocator: arena),
      null,
      const WINDOW_STYLE(0),
      0,
      0,
      0,
      0,
      HWND_MESSAGE,
      null,
      null,
      null,
    );
    return result.value.address;
  });

  @override
  bool open(int window) =>
      OpenClipboard(HWND(Pointer.fromAddress(window))).value;

  @override
  bool empty() => EmptyClipboard().value;

  @override
  bool setText(String text) {
    final units = text.codeUnits;
    final memory = GlobalAlloc(GMEM_MOVEABLE, (units.length + 1) * 2).value;
    if (memory.address == 0) return false;
    final locked = GlobalLock(memory).value;
    if (locked.address == 0) {
      GlobalFree(memory);
      return false;
    }
    final target = locked.cast<Uint16>().asTypedList(units.length + 1);
    target.setAll(0, units);
    target[units.length] = 0;
    GlobalUnlock(memory);
    final set = SetClipboardData(CF_UNICODETEXT, HANDLE(memory)).value;
    if (set.address == 0) {
      // The clipboard did not take the memory, so it is still ours.
      GlobalFree(memory);
      return false;
    }
    return true;
  }

  @override
  bool close() => CloseClipboard().value;

  @override
  void destroyWindow(int window) {
    DestroyWindow(HWND(Pointer.fromAddress(window)));
  }
}
