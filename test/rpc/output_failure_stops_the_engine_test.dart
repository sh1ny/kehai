import 'package:kehai/kehai.dart';
import 'package:test/test.dart';

import '../support/fake_provider.dart';
import '../support/gated_sink.dart';
import '../support/rpc_support.dart';

/// A rig whose next flush after the snapshot is held.
Future<(RpcRig, HeldFlush, GatedSink)> _held() async {
  late GatedSink sink;
  final rig = await rpcRig(
    FakeProvider.steps(const []),
    output: (inner) => sink = GatedSink(inner),
  );
  await rig.nextOfType('snapshot');
  final held = sink.holdNext();
  rig.answerer.withdraw('hold');
  await held.reached;
  return (rig, held, sink);
}

/// Whether the server returned within a hang guard, input still open.
Future<int> _exited(RpcRig rig) =>
    rig.exit.timeout(const Duration(seconds: 30));

// engine-rpc → Output failure stops the engine.
void main() {
  test('Output failure while command reading is paused', () async {
    final (rig, held, sink) = await _held();
    rig.answerer.withdraw(
      'k' * (1024 * 1024 - rig.server.pendingReliableBytes),
    );
    expect(rig.server.pendingReliableBytes, greaterThan(1024 * 1024));
    rig.send({
      'type': 'steer',
      'id': 's1',
      'text': 'wait',
      'exchange': 'x-00000001',
      'request': 'r1',
    });
    await pumpEventQueue();
    final delivered = sink.flushes;

    held.fail();

    expect(await _exited(rig), 1);
    expect(rig.server.outputFailed, isTrue);
    expect(rig.server.pendingReliableBytes, 0);
    expect(rig.writer.tree.get(SessionPath.parse('meta/requests/s1')), isNull);
    expect(sink.flushes, delivered, reason: 'nothing delivered after it');
  });

  test('Output failure while command reading is enabled', () async {
    final (rig, held, _) = await _held();
    expect(rig.server.pendingReliableBytes, lessThan(1024 * 1024));

    held.fail();
    await pumpEventQueue();
    rig.send({'type': 'select', 'model': 'gpt-5.5', 'effort': 'high'});
    await pumpEventQueue();

    expect(await _exited(rig), 1);
    expect(rig.driver.selection.selection, 0);
    expect(rig.driver.selection.effort, isNull);
  });
}
