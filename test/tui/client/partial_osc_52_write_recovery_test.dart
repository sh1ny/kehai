// A failed OSC 52 write is followed by the recovery write before any other
// output; a failed recovery gives the output up and shuts the client down.
@Timeout(Duration(minutes: 3))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:isolate';

import 'package:kehai/src/tui/app/fullscreen_client.dart';
import 'package:kehai/src/tui/clipboard/clipboard_routes.dart';
import 'package:kehai/src/tui/clipboard/copier.dart';
import 'package:kehai/src/tui/input/events.dart';
import 'package:kehai/src/tui/view/dock_layout.dart';
import 'package:test/test.dart';

import 'client_support.dart';
import 'clipboard_rig.dart';
import 'tree_rig.dart';

String osc52(String text) =>
    'osc52 \x1b]52;c;${base64.encode(utf8.encode(text))}\x07';

void main() {
  test('Partial OSC 52 write recovered', () async {
    final out = FakeOutput()..acceptAll = false;
    final rig = CopyRig((_) => Osc52Clipboard(out));
    rig.copyNow('first');
    rig.copy('waiting');
    // The output took part of the sequence, then reported the failure.
    out.fail();
    await settle();
    expect(out.ops, [osc52('first'), 'recover']);
    expect(rig.copier.admitFrame(), isFalse, reason: 'nothing behind it');
    rig.build();
    expect(out.ops, hasLength(2), reason: 'the waiting copy has not started');

    out.accept();
    await settle();
    expect(rig.notices, [CopyNotices.writeFailed]);
    rig.build();
    expect(out.ops, [osc52('first'), 'recover', osc52('waiting')]);
  });

  test('Partial OSC 52 write with failed recovery', () async {
    final out = FakeOutput()..acceptAll = false;
    final rig = CopyRig((_) => Osc52Clipboard(out));
    rig.copyNow('first');
    rig.copy('waiting');
    out.fail();
    await settle();
    out.fail();
    await settle();
    expect(rig.lost, 1);
    expect(rig.copier.admitFrame(), isFalse);
    expect(rig.copier.hasWaiting, isFalse);
    expect(rig.notices, isEmpty);
    rig.copy('later');
    rig.build();
    expect(out.ops, [osc52('first'), 'recover']);

    // In the client, the lost output shuts down with a nonzero status and
    // reports on standard error.
    final (exit, err) = await Isolate.run(_clientLosesOutput);
    expect(exit, isNot(0));
    expect(err, contains('terminal output failed'));
  });
}

/// Copies a transcript row in the fullscreen client over an output whose
/// OSC 52 write and recovery write both fail.
Future<(int, String)> _clientLosesOutput() async {
  final terminal = RecordingTerminal();
  final engine = FakeEngine();
  final input = StreamController<InputEvent>();
  final frames = <ScreenFrame>[];
  final out = FakeOutput()..acceptAll = false;
  final err = StringBuffer();
  final done = runFullscreenClient(
    engine: engine,
    input: input.stream,
    backend: terminal.backend,
    err: err,
    onWritten: frames.add,
    clipboard: Osc52Clipboard(out),
    shutdownGuard: () async {},
  );
  engine.emit({
    'type': 'snapshot',
    'offset': 1,
    'turn': 1,
    'tree': treeOf(
      exchangeState: 'completed',
      steps: {
        stepKey(1): step(output: [textEntry('copy me')]),
      },
    ),
  });
  await until(
    () => frames.any((f) => f.rows.any((r) => r.text.contains('copy me'))),
  );
  final row = frames.last.rows.indexWhere((r) => r.text.contains('copy me'));
  input
    ..add(MouseEvent(MouseAction.press, button: 0, column: 1, row: row + 1))
    ..add(MouseEvent(MouseAction.move, button: 0, column: 7, row: row + 1))
    ..add(MouseEvent(MouseAction.release, button: 0, column: 7, row: row + 1));
  await until(() => out.pending.isNotEmpty);
  out.fail();
  await until(() => out.pending.isNotEmpty);
  out.fail();
  final exit = await done;
  return (exit, err.toString());
}
