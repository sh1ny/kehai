import 'package:test/test.dart';

import '../support/fake_provider.dart';
import '../support/rpc_support.dart';
import '../support/steering_support.dart';

// engine-rpc → Ready for the next submit.
void main() {
  test('Submit right after completion', () async {
    late RpcRig rig;
    rig = await rpcRig(FakeProvider.steps([textOnly('one'), textOnly('two')]));
    await rig.nextOfType('snapshot');
    submitOver(rig, 'r1');
    // The next submit goes out on the very update that completes r1.
    await rig.requestSettled('r1');
    final from = rig.events.length;
    submitOver(rig, 'r2');

    final reply = await rig.answerTo('r2', from: from);
    expect(reply['type'], 'reply');
    expect(reply['state'], 'admitted');
    await rig.requestSettled('r2');
  });
}
