/// terminal-client → Queue and composer rows.
library;

import 'package:kehai/src/tui/view/dock_layout.dart';
import 'package:test/test.dart';

import 'client_support.dart';

void main() {
  test('Many queued messages', () {
    final model = sizedModel(60, 12);
    queueMessages(model, 7);
    final frame = frameOf(model);
    expect(frame.texts(RowKind.queue), [
      '· queued message 1',
      '· queued message 2',
      '· queued message 3',
      '+4 queued',
    ]);

    // The composer grows to a third of the rows and scrolls to the cursor.
    model.draft.replace([for (var i = 1; i <= 8; i++) 'row $i'].join('\n'));
    final grown = frameOf(model);
    expect(grown.texts(RowKind.composer), [
      '  row 5',
      '  row 6',
      '  row 7',
      '  row 8',
    ]);
    expect(grown.count(RowKind.transcript), 3);
  });
}
