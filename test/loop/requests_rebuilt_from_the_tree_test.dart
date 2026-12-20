import 'package:kehai/kehai.dart';
import 'package:test/test.dart';

import '../support/loop_support.dart';
import '../support/session_support.dart';
import '../support/steering_support.dart';

// agent-loop → Requests rebuilt from the tree.
void main() {
  const reasoning = {
    'type': 'reasoning',
    'id': 'rs-old',
    'encrypted_content': 'opaque-old-reasoning',
  };

  /// A rig for [model] on provider `openai` whose session holds exchange 1
  /// and its completed step 2: a reasoning item and an answer, recorded
  /// under [stepModel], with [lineage] merged into the step when given.
  /// Neither records a context key.
  Future<SteerRig> seeded(
    String model, {
    String stepModel = 'gpt-5.5',
    Map<String, Object?>? lineage,
  }) async {
    final rig = await SteerRig.create(
      [textOnly('new answer')],
      providerId: 'openai',
      model: model,
    );
    addTearDown(rig.close);
    await seedExchange(rig.writer, 1, 'old prompt');
    await seedStep(
      rig.writer,
      2,
      exchange: 1,
      output: [
        {'type': 'reasoning', 'item': reasoning},
        textEntry('old answer'),
      ],
    );
    await rig.writer.apply(
      rec(2, 'body/steps/s-00000002', Op.merge, {
        'model': stepModel,
        'lineage': ?lineage,
      }),
    );
    return rig;
  }

  /// Whether the exchange of the last submit captured a context.
  void expectContextCaptured(SteerRig rig) {
    final key = rig.exchange['context'];
    expect(key, isA<String>());
    expect(
      rig.writer.tree.get(SessionPath.parse('body/contexts/$key')),
      isNotNull,
    );
  }

  test('Session from before this change', () async {
    final rig = await seeded('gpt-5.5');

    await (await rig.start('r3', 'new prompt')).done;

    expectContextCaptured(rig);
    final request = rig.provider.requests.single;
    expect(describe(request), [
      'user:old prompt',
      'reasoning:rs-old',
      'assistant:old answer',
      'user:new prompt',
      'sensorium',
    ]);
    expect(
      request.items.whereType<OpaqueReasoningItem>().single.json,
      reasoning,
    );
  });

  test('Legacy session resumed under another model', () async {
    final rig = await seeded('gpt-6.3-astra', stepModel: 'gpt-6.1-sol');

    await (await rig.start('r3', 'new prompt')).done;

    expectContextCaptured(rig);
    expect(describe(rig.provider.requests.single), [
      'user:old prompt',
      'assistant:old answer',
      'user:new prompt',
      'sensorium',
    ]);
  });

  Map<String, Object?> lineageOf(String model, String instructions) => {
    'provider': 'openai',
    'route': 'chatgpt-account',
    'model': model,
    'instructions': instructions,
    'tools': 't1',
  };

  test('Reasoning from another model, no boundary', () async {
    final rig = await seeded(
      'gpt-6.3-astra',
      stepModel: 'gpt-6.1-sol',
      lineage: lineageOf('gpt-6.1-sol', 'a1'),
    );
    await seedStep(
      rig.writer,
      3,
      exchange: 1,
      output: [callEntry('c1', 'read')],
    );
    await seedCall(
      rig.writer,
      ResultStore(rig.writer.sessionDir),
      callId: 'c1',
      modelText: 'contents',
    );

    await (await rig.start('r4', 'new prompt')).done;

    expect(describe(rig.provider.requests.single), [
      'user:old prompt',
      'assistant:old answer',
      'call:c1',
      'output:c1',
      'user:new prompt',
      'sensorium',
    ]);
  });

  test('Reasoning from another model after an instruction change', () async {
    final rig = await seeded(
      'gpt-6.3-astra',
      stepModel: 'gpt-6.1-sol',
      lineage: lineageOf('gpt-6.1-sol', 'a1'),
    );

    final result = await (await rig.start('r3', 'new prompt')).done;

    expect(result.state, 'done');
    expect(rig.provider.requests, hasLength(1));
    expect(
      rig.provider.requests.single.items.whereType<OpaqueReasoningItem>(),
      isEmpty,
    );
  });

  test('Steer on a cancelled step', () async {
    final rig = await SteerRig.create([textOnly('new answer')]);
    addTearDown(rig.close);
    await seedExchange(rig.writer, 1, 'old prompt', state: 'cancelled');
    await seedStep(
      rig.writer,
      2,
      exchange: 1,
      state: 'cancelled',
      partial: 'half an answ',
    );
    await listSteers(rig.writer, 2, [('s1', 'use the fake clock')]);

    await (await rig.start('r3', 'new prompt')).done;

    final request = rig.provider.requests.single;
    // The steer sits at the step's place, right after the prompt it
    // steered; the interrupted-request note and the new prompt follow.
    final items = describe(request);
    expect(items.take(2), ['user:old prompt', 'user:use the fake clock']);
    expect(items.skip(2), containsAllInOrder(['user:new prompt', 'sensorium']));
    expect(
      request.items.whereType<AssistantMessage>().where(
        (m) => m.text.contains('half'),
      ),
      isEmpty,
    );
  });
}
