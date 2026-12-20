import 'package:test/test.dart';

import '../support/fake_provider.dart';
import '../support/rpc_support.dart';

// engine-rpc → Fixed reply destinations.
void main() {
  test('Selection refused by destination', () async {
    final rig = await rpcRig(FakeProvider.steps(const []));
    await rig.nextOfType('snapshot');

    rig.send({'type': 'select', 'model': 'gpt-0'});

    final refusal = await rig.answerTo('select');
    expect(refusal['type'], 'error');
    expect(refusal['to'], 'select');
  });

  test('Interrupt failure addressed', () async {
    final rig = await rpcRig(
      FakeProvider.steps(const []),
      interruptExchange: () async => throw StateError('cancel broke'),
    );
    await rig.nextOfType('snapshot');

    rig.send({'type': 'interrupt'});

    expect(await rig.answerTo('interrupt'), {
      'type': 'error',
      'to': 'interrupt',
      'message': 'interrupt failed: StateError',
    });
    rig.send({'type': 'status', 'id': 'q1'});
    expect((await rig.answerTo('q1'))['state'], 'not-admitted');
  });
}
