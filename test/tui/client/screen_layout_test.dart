/// terminal-client → Screen layout.
library;

import 'package:kehai/src/tui/view/dock_layout.dart';
import 'package:test/test.dart';

import 'client_support.dart';

/// [frame]'s row kinds from the bottom up, transcript rows left out.
List<RowKind> _dock(ScreenFrame frame) => [
  for (final r in frame.rows.reversed)
    if (r.kind != RowKind.transcript) r.kind,
];

void main() {
  test('Running turn', () {
    final clock = TestClock();
    final model = sizedModel(80, 24, clock: clock);
    queueMessages(model, 1);
    runTurn(model);
    clock.now = const Duration(seconds: 12);
    final frame = frameOf(model);
    expect(_dock(frame), [
      RowKind.status,
      RowKind.composer,
      RowKind.working,
      RowKind.queue,
    ]);
    expect(frame.texts(RowKind.queue), ['· queued message 1']);
    expect(frame.texts(RowKind.working).single, contains('12s'));
    expect(frame.texts(RowKind.working).single, contains('Esc to stop'));
    expect(frame.rows, hasLength(24));
  });

  test('Small window', () {
    final model = sizedModel(60, 12);
    openPermission(model, 'write', {
      'path': 'lib/a.dart',
      'target': 'lib/a.dart',
      'outside': false,
      'content': 'one\ntwo\nthree\nfour\nfive\n',
    });
    final frame = frameOf(model);
    expect(frame.rows, hasLength(12));
    expect(frame.count(RowKind.status), 1);
    expect(frame.count(RowKind.composer), 1);
    expect(frame.count(RowKind.transcript), 2);
    expect(frame.texts(RowKind.promptTitle), ['permission: write']);
    expect(frame.count(RowKind.choice), 1);
    expect(frame.texts(RowKind.target), ['lib/a.dart']);
    // A lead line and five content lines: six rows, four shown.
    expect(frame.count(RowKind.preview), 5);
    expect(frame.texts(RowKind.preview).last, '+2 rows (Ctrl+O)');
  });
}
