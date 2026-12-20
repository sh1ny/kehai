// Fakes for the clipboard routes: a helper process the test settles step
// by step, Win32 calls that answer as configured, and a terminal output
// whose writes the test completes. Time is the injected clock.
import 'dart:async';
import 'dart:convert';

import 'package:kehai/src/tui/clipboard/clipboard_routes.dart';
import 'package:kehai/src/tui/clipboard/copier.dart';
import 'package:kehai/src/tui/clipboard/selection_copy.dart';
import 'package:kehai/src/tui/model/transcript.dart';

import 'client_support.dart';

/// A helper process: its input write, input close and exit complete when
/// the test says.
final class FakeHelper implements HelperProcess {
  FakeHelper(this.name);

  final String name;
  final written = <int>[];
  final _write = Completer<void>();
  final _close = Completer<void>();
  final _exit = Completer<int>();
  var writeCalls = 0;
  var closeCalls = 0;
  var kills = 0;

  /// What a kill does: true kills the process, which exits with 143.
  var killWorks = true;

  /// Whether a successful kill ends the process at once.
  var exitOnKill = true;

  /// Whether the write is accepted as soon as it is called.
  var acceptWrites = true;

  /// Whether the close completes as soon as it is called.
  var acceptClose = true;

  bool get exited => _exit.isCompleted;

  @override
  Future<void> write(List<int> bytes) {
    writeCalls++;
    written.addAll(bytes);
    if (acceptWrites && !_write.isCompleted) _write.complete();
    return _write.future;
  }

  @override
  Future<void> close() {
    closeCalls++;
    if (acceptClose && !_close.isCompleted) _close.complete();
    return _close.future;
  }

  @override
  Future<int> get exitCode => _exit.future;

  @override
  bool kill() {
    kills++;
    if (!killWorks) return false;
    if (exitOnKill) exit(143);
    return true;
  }

  void acceptWrite() => _write.complete();
  void failWrite() =>
      _write.completeError(const FileSystemFault('broken pipe'));
  void acceptClosing() => _close.complete();
  void failClose() => _close.completeError(const FileSystemFault('closed'));

  void exit(int status) {
    if (!_exit.isCompleted) _exit.complete(status);
  }

  String get text => utf8.decode(written);
}

/// A stand-in for an I/O error.
final class FileSystemFault implements Exception {
  const FileSystemFault(this.message);
  final String message;
}

/// Starts fake helpers: at once, or held at a gate the test opens.
final class FakeStarter {
  FakeStarter([this.name = 'xclip']);

  final String name;
  final helpers = <FakeHelper>[];
  final gates = <Completer<HelperProcess>>[];

  /// Whether starts are held at a gate.
  var hold = false;

  /// Whether the next start throws at once, as when the executable cannot
  /// be run.
  var throwNext = false;

  /// Sets up each helper as it is made.
  void Function(FakeHelper)? configure;

  /// How many helpers have not exited.
  int get running => helpers.where((h) => !h.exited).length;

  Future<HelperProcess> start() {
    if (throwNext) {
      throwNext = false;
      throw const FileSystemFault('cannot run');
    }
    final helper = FakeHelper(name);
    configure?.call(helper);
    if (!hold) {
      helpers.add(helper);
      return Future.value(helper);
    }
    final gate = Completer<HelperProcess>();
    gates.add(gate);
    return gate.future;
  }

  /// Lets the start held at gate [i] yield a process.
  FakeHelper release(int i) {
    final helper = FakeHelper(name);
    configure?.call(helper);
    helpers.add(helper);
    gates[i].complete(helper);
    return helper;
  }

  /// Fails the start held at gate [i].
  void fail(int i) => gates[i].completeError(const FileSystemFault('no'));

  HelperClipboard get route => HelperClipboard(name, start);
}

/// Win32 clipboard calls that answer as configured and are recorded.
final class FakeWin32 implements Win32Clipboard {
  final calls = <String>[];
  final threads = <int>[];
  var thread = 7;
  var window = 0x10;
  var createWorks = true;
  var openWorks = true;
  var emptyWorks = true;
  var setWorks = true;
  var closeWorks = true;
  final texts = <String>[];

  /// The calls on the clipboard itself, owner window calls left out.
  List<String> get clipboardCalls => [
    for (final c in calls)
      if (c != 'create' && !c.startsWith('destroy') && c != 'thread') c,
  ];

  @override
  int currentThread() {
    calls.add('thread');
    threads.add(thread);
    return thread;
  }

  @override
  int createWindow() {
    calls.add('create');
    return createWorks ? ++window : 0;
  }

  @override
  bool open(int window) {
    calls.add('open $window');
    return openWorks;
  }

  @override
  bool empty() {
    calls.add('empty');
    return emptyWorks;
  }

  @override
  bool setText(String text) {
    calls.add('set');
    texts.add(text);
    return setWorks;
  }

  @override
  bool close() {
    calls.add('close');
    return closeWorks;
  }

  @override
  void destroyWindow(int window) => calls.add('destroy $window');
}

/// A terminal output whose writes complete when the test says, and the
/// frames written to it.
final class FakeOutput implements ClipboardOutput {
  /// Every operation in order: `osc52 <payload>`, `recover`, `repaint`,
  /// `frame <text>`.
  final ops = <String>[];
  final pending = <Completer<void>>[];

  /// Whether writes complete as soon as they are called.
  var acceptAll = true;

  @override
  Future<void> write(String sequence) {
    ops.add('osc52 $sequence');
    return _pend();
  }

  @override
  Future<void> recover() {
    ops.add('recover');
    return _pend();
  }

  @override
  void repaint() => ops.add('repaint');

  Future<void> _pend() {
    final done = Completer<void>();
    if (acceptAll) {
      done.complete();
    } else {
      pending.add(done);
    }
    return done.future;
  }

  /// Completes the oldest held write.
  void accept() => pending.removeAt(0).complete();

  /// Fails the oldest held write.
  void fail() =>
      pending.removeAt(0).completeError(const FileSystemFault('output'));
}

/// The blocks a copy reads, changed by the test.
final class ListSource implements CopySource {
  ListSource(this.blocks);

  @override
  List<Block> blocks;

  @override
  var generation = 0;

  @override
  var folded = true;

  /// Held tail lines by handle.
  final tails = <String, Map<int, String>>{};

  /// Held page lines by handle.
  final lines = <String, Map<int, String>>{};
  final totals = <String, int>{};

  @override
  Map<int, String>? tailLines(String handle) => tails[handle];

  @override
  String? pageLine(String handle, int line) => lines[handle]?[line];

  @override
  int? totalOf(String handle) => totals[handle];
}

/// A text block keyed [key].
Block textBlock(String key, String text, {bool active = false}) => Block(
  key: key,
  kind: BlockKind.text,
  title: '',
  text: text,
  active: active,
);

/// A settled card keyed [key] for a call of [tool] with [argument], whose
/// result is [handle].
Block cardBlock(
  String key, {
  String tool = 'bash',
  String argument = '',
  String? handle = 'h1',
}) => Block(
  key: key,
  kind: BlockKind.card,
  title: '',
  text: '',
  active: false,
  card: CardFacts(
    tool: tool,
    argument: argument,
    status: 'settled',
    label: 'settled',
    handle: handle,
  ),
);

/// A copier on [route] at a test clock, with the notices it showed.
final class CopyRig {
  CopyRig(ClipboardRoute Function(CopyRig) route) {
    copier = Copier(
      route: route(this),
      clock: clock.call,
      notice: notices.add,
      outputLost: () => lost++,
    );
  }

  final clock = TestClock();
  final notices = <String>[];
  late final Copier copier;
  var lost = 0;

  /// Asks for a copy of [text] as one text block, and returns its payload.
  SelectionCopy copy(String text) {
    final source = ListSource([textBlock('body/steps/s-1', text)]);
    final payload = SelectionCopy(
      source,
      const SelectionPoint(0, 0),
      SelectionPoint(0, text.length),
    );
    copier.request(payload);
    return payload;
  }

  /// Asks for a copy of a loaded result line holding [line]: the first
  /// line of a folded card's tail.
  SelectionCopy copyResultLine(String line) {
    final source = ListSource([cardBlock('body/calls/c-1')]);
    source.tails['h1'] = {1: line};
    final payload = SelectionCopy(
      source,
      const SelectionPoint(0, 0, part: SelectionPart.output, line: 1),
      SelectionPoint(0, line.length, part: SelectionPart.output, line: 1),
    );
    copier.request(payload);
    return payload;
  }

  /// Runs frames until the running copy has its text.
  void build() {
    for (var i = 0; i < 1000 && copier.needsFrame; i++) {
      copier.frame();
    }
  }

  /// Moves the clock to [ms] and lets the copier see it.
  void at(int ms) {
    clock.now = Duration(milliseconds: ms);
    copier.tick();
  }

  /// Copies [text] and builds it at once.
  SelectionCopy copyNow(String text) {
    final payload = copy(text);
    build();
    return payload;
  }
}

/// Lets futures settle.
Future<void> settle() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}
