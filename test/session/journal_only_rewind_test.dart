import 'package:kehai/kehai.dart';
import 'package:test/test.dart';

import '../support/loop_support.dart';
import '../support/session_support.dart';

// session-tree → Journal-only rewind.
void main() {
  test('Rewind that restores a running exchange', () async {
    final w = await createWriter(await tempDir());
    await seedExchange(w, 1, 'go', state: 'running');
    await seedStep(w, 1, exchange: 1);
    await w.apply(
      rec(2, 'body/exchanges/x-00000001', Op.merge, {
        'state': 'done',
        'last': 2,
      }),
    );
    final before = journalOf(w.sessionDir).readAsLinesSync();

    await w.rewind(1);

    final after = journalOf(w.sessionDir).readAsLinesSync();
    expect(after.sublist(0, before.length), before);
    expect(after, hasLength(before.length + 2));
    expect(after[before.length], contains('"rewind"'));
    expect(after[before.length + 1], contains('"body/exchanges/x-00000001"'));
    expect(after[before.length + 1], contains('"rewound"'));
    final exchange = w.tree.get(SessionPath.parse('body/exchanges/x-00000001'));
    expect(exchange, containsPair('state', 'cancelled'));
    expect(
      w.tree.get(SessionPath.parse('body/steps/s-00000001')),
      containsPair('state', 'completed'),
    );
  });
}
