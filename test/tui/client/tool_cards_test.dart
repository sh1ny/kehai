// Tool cards: head, folded tail, foot and elapsed time.
import 'package:kehai/src/tui/input/events.dart';
import 'package:kehai/src/tui/view/dock_layout.dart';
import 'package:test/test.dart';

import 'client_support.dart';
import 'tree_rig.dart';

final _output = [for (var i = 1; i <= 120; i++) 'test line $i'];

/// A running exchange whose committed step calls `c1`.
TreeRig _rigWithStep() => TreeRig()
  ..snapshot(
    treeOf(
      steps: {
        stepKey(2): step(output: [callEntry('c1')]),
      },
    ),
    turn: 2,
  );

void main() {
  test('Folded bash card', () {
    final rig = _rigWithStep();
    rig.update('body/calls/c1', 'set', call(status: 'pending'), turn: 2);
    rig.update('body/calls/c1', 'merge', {'status': 'running'}, turn: 2);
    rig.at(const Duration(milliseconds: 3200));
    rig.update('body/calls/c1', 'merge', {
      'status': 'settled',
      'envelope': 'ok',
      'summary': 'exit 0, 120 lines',
      'result': {'handle': 'h1', 'complete': true},
    }, turn: 2);

    final tail = rig.reads.single;
    expect([tail['handle'], tail['from'], tail['lines']], ['h1', -4, 4]);
    rig.reply(tail, _output);

    final rows = rig.shown;
    final head = rows.indexOf('bash dart test');
    expect(head, isNonNegative);
    expect(rows.sublist(head + 1, head + 7), [
      '+116 lines (Ctrl+O)',
      'test line 117',
      'test line 118',
      'test line 119',
      'test line 120',
      'ok · exit 0, 120 lines · 3.2s',
    ]);
    expect(rig.text, isNot(contains('test line 116')));
  });

  test('Running card', () {
    final rig = _rigWithStep();
    rig.event({
      'type': 'update',
      'offset': 50,
      'record': {
        'turn': 2,
        'path': 'body/exchanges/x-00000001',
        'op': 'merge',
        'value': {'state': 'running'},
      },
    });
    rig.update('body/calls/c1', 'set', call(status: 'pending'), turn: 2);
    rig.update('body/calls/c1', 'merge', {'status': 'running'}, turn: 2);
    rig.at(const Duration(seconds: 5));

    final rows = rig.shown;
    final head = rows.indexOf('bash dart test');
    expect(rows[head + 1], 'running');
    expect(rig.reads, isEmpty);
    final working = frameOf(rig.model).rows
        .where((row) => row.kind == RowKind.working);
    expect(working.map((row) => row.runs.map((r) => r.text).join()), [
      startsWith('working 5s'),
    ]);
  });

  test('Card from a snapshot', () {
    final rig = TreeRig();
    rig.snapshot(
      treeOf(
        exchangeState: 'completed',
        steps: {
          stepKey(2): step(output: [callEntry('c1')]),
        },
        calls: {'c1': call(summary: 'exit 0, 120 lines', handle: 'h1')},
      ),
      turn: 3,
    );
    rig.reply(rig.reads.single, _output);

    final rows = rig.shown;
    final head = rows.indexOf('bash dart test');
    expect(rows[head + 6], 'ok · exit 0, 120 lines');
    expect(rig.text, isNot(matches(RegExp(r'\d+\.\ds'))));

    // Ctrl+O unfolds every card: the hint goes and the view, which follows
    // the end, reads the last page.
    final before = rig.reads.length;
    rig.input(const KeyEvent(Key.char, char: 'o', ctrl: true));
    expect(rig.text, isNot(contains('+116 lines')));
    expect(rig.reads.skip(before).map((r) => r['from']), contains(81));
  });
}
