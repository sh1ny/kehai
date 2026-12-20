import 'package:kehai/kehai.dart';
import 'package:test/test.dart';

import '../../support/lineage_support.dart';
import '../../support/loop_support.dart';
import '../../support/session_support.dart';

void main() {
  test('Suffix reasoning from another model', () async {
    final w = await createWriter(await tempDir());
    addTearDown(w.close);
    await seedExchange(w, 1, 'go');
    await lineageStep(w, 1, [
      cut('A'),
      textEntry('ready'),
    ], model: 'gpt-6.3-astra');
    // A suffix step recorded under another model of the same route.
    await lineageStep(w, 2, [
      thought('r2'),
      textEntry('later'),
    ], model: 'gpt-6.1-sol');

    final built = await builderFor(w, 'gpt-6.3-astra').build(w.tree, turn: 3);

    expect(reasoningIds(built), isEmpty);
    expect(
      built.request.items.whereType<OpaqueCompactionItem>().single.json['id'],
      'A',
    );
    expect(
      built.request.items.whereType<AssistantMessage>().map((m) => m.text),
      containsAll(['ready', 'later']),
    );
  });
}
