import 'package:test/test.dart';

import '../support/fake_provider.dart';
import '../support/result_read_support.dart';
import '../support/rpc_support.dart';

// engine-rpc → Empty result pages.
void main() {
  test('Start past the end', () async {
    final rig = await rpcRig(FakeProvider.steps(const []));
    await rig.nextOfType('snapshot');
    final handle = await seedLines(rig, [for (var i = 1; i <= 120; i++) 'l$i']);

    sendRead(rig, 'p1', handle, from: 200);

    expect(await rig.answerTo('p1'), {
      'type': 'reply',
      'to': 'p1',
      'ok': true,
      'from': 200,
      'last': 199,
      'total': 120,
      'cut': false,
      'lines': <Object?>[],
    });
  });

  test('Empty result', () async {
    final rig = await rpcRig(FakeProvider.steps(const []));
    await rig.nextOfType('snapshot');
    final handle = await seedLines(rig, const []);

    sendRead(rig, 'p1', handle);

    final reply = await rig.answerTo('p1');
    expect(reply['lines'], isEmpty);
    expect(reply['from'], 1);
    expect(reply['last'], 0);
    expect(reply['total'], 0);
  });
}
