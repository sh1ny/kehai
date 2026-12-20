import 'package:test/test.dart';

import '../support/fake_provider.dart';
import '../support/rpc_support.dart';
import '../support/steering_support.dart';

// session-tree → Request admission and outcome correlation.
void main() {
  test('Dismiss is not admitted', () async {
    final rig = await rpcRig(FakeProvider.steps([]));
    await rig.nextOfType('snapshot');
    await seedDroppedSteer(rig.writer, 's1');
    await seedDroppedSteer(rig.writer, 's2');

    rig.send({'type': 'dismiss', 'id': 'd1', 'request': 's1'});
    final first = await rig.answerTo('d1');
    final from = rig.events.length;
    rig.send({'type': 'dismiss', 'id': 'd1', 'request': 's2'});
    final second = await rig.answerTo('d1', from: from);

    expect(first['type'], 'reply');
    expect(second['type'], 'reply');
    expect(
      rig.events.where((e) => e['message'] == 'request id collision'),
      isEmpty,
    );
    expect(requestOf(rig.writer, 's1'), containsPair('dismissed', true));
    expect(requestOf(rig.writer, 's2'), containsPair('dismissed', true));
    expect(requestOf(rig.writer, 'd1'), isNull);
  });
}
