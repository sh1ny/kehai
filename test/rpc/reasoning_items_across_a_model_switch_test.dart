import 'package:kehai/kehai.dart';
import 'package:test/test.dart';

import '../support/fake_provider.dart';
import '../support/rpc_support.dart';
import '../support/selection_support.dart';
import '../support/session_support.dart';

const _sol = 'gpt-6.1-sol';
const _astra = 'gpt-6.3-astra';

/// Runs one exchange under sol whose first step holds reasoning, a call and
/// its output, then selects astra and runs a second exchange. [between]
/// runs after the first exchange, before the switch.
Future<ModelRequest> _afterSwitch({
  Future<void> Function(RpcRig rig)? between,
}) async {
  final rig = await rpcRig(
    FakeProvider.steps([
      [reasoningOut('r1'), callOf('c1', 'read', '{"path":"a.txt"}'), toolUse],
      textOnly('answer'),
      textOnly('next'),
    ]),
    tools: {'read': HookTool((_) async {})},
    model: _sol,
    models: const [
      ModelInfo(id: _sol, name: 'sol'),
      ModelInfo(id: _astra, name: 'astra'),
    ],
  );
  final snapshot = await rig.nextOfType('snapshot');
  rig.send({
    'type': 'submit',
    'id': 'r1',
    'text': 'go',
    'turn': snapshot['turn'],
  });
  await rig.requestSettled('r1');
  await between?.call(rig);

  var from = rig.events.length;
  rig.send({'type': 'select', 'model': _astra});
  expect((await rig.answerTo('select', from: from))['type'], 'reply');
  from = rig.events.length;
  rig.send({
    'type': 'submit',
    'id': 'r2',
    'text': 'more',
    'turn': rig.writer.currentTurn,
  });
  final answer = await rig.answerTo('r2', from: from);
  expect(answer['type'], 'reply', reason: '$answer');
  await rig.requestSettled('r2');
  final request = rig.provider.requests.last;
  expect(request.model, _astra);
  return request;
}

void _withoutReasoning(ModelRequest request) {
  final items = request.items;
  expect(items.whereType<OpaqueReasoningItem>(), isEmpty);
  expect(items.whereType<ToolCallItem>().map((c) => c.callId), ['c1']);
  expect(items.whereType<ToolOutputItem>().map((o) => o.callId), ['c1']);
  expect(
    items.whereType<AssistantMessage>().map((m) => m.text),
    contains('answer'),
  );
}

void main() {
  test('Earlier reasoning under another model', () async {
    _withoutReasoning(await _afterSwitch());
  });

  test('Model switch after an instruction change', () async {
    final request = await _afterSwitch(
      between: (rig) async {
        // The workspace instructions changed after step 1 was recorded.
        final lineage = recordedLineage(rig.writer, 1);
        await rig.writer.apply(
          rec(rig.writer.currentTurn, 'body/steps/s-00000001', Op.merge, {
            'lineage': {...lineage, 'instructions': 'a1'},
          }),
        );
      },
    );
    _withoutReasoning(request);
  });
}
