/// terminal-client → Line feeds in safe text.
library;

import 'package:kehai/src/tui/view/dock_layout.dart';
import 'package:test/test.dart';

import 'client_support.dart';

void main() {
  test('Line feed in a target', () async {
    final model = sizedModel(60, 12);
    openPermission(model, 'bash', {'command': 'echo ok\nrm -rf build'});
    final frame = frameOf(model);
    expect(frame.texts(RowKind.target), [r'echo ok\u{000A}rm -rf build']);
    final y = frame.rows.indexWhere((r) => r.kind == RowKind.target);
    final state = await paint(frame, 60, 12);
    expect(cells(state, 7, y, 8).first, ('\\', true));
    expect(
      cells(state, 7, y, 8),
      everyElement(isA<(String, bool)>().having((c) => c.$2, 'reverse', true)),
    );
    expect(cells(state, 15, y, 1), [('r', false)]);
  });
}
