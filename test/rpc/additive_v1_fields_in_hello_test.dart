import 'package:kehai/kehai.dart';
import 'package:test/test.dart';

import '../support/client_support.dart';
import '../support/fake_provider.dart';
import '../support/rpc_support.dart';

// engine-rpc → Additive v1 fields in hello.
void main() {
  test('Hello fields', () async {
    final rig = await rpcRig(
      FakeProvider.steps(const []),
      model: 'gpt-6.1-sol',
      effort: 'high',
      models: const [
        ModelInfo(id: 'gpt-6.1-sol', name: 'Sol'),
        ModelInfo(id: 'gpt-5.5', name: 'GPT-5.5'),
      ],
    );

    final hello = await rig.nextOfType('hello');

    expect(hello['protocol'], 1);
    expect(hello['model'], 'gpt-6.1-sol');
    expect(hello['effort'], 'high');
    expect(hello['efforts'], [
      'none',
      'minimal',
      'low',
      'medium',
      'high',
      'xhigh',
    ]);
    expect(hello['models'], ['gpt-6.1-sol', 'gpt-5.5']);
    expect(hello['selection'], isA<int>());
    expect(hello['sensorium'], {
      'maxTokens': rig.runtime.config.sensorium.maxTokens,
    });
  });

  test('Line client ignores new fields', () async {
    final rig = clientRig();
    rig.engine.emit({
      'type': 'hello',
      'protocol': 1,
      'session': 's-test',
      'workspace': '/ws',
      'model': 'gpt-6.1-sol',
      'effort': 'high',
      'selection': 3,
      'models': ['gpt-6.1-sol'],
      'efforts': ['none', 'minimal', 'low', 'medium', 'high', 'xhigh'],
      'sensorium': {'maxTokens': 2000},
      'resumed': {'requests': 0, 'calls': 0, 'jobs': 0, 'exchanges': 0},
    });
    rig.engine.emit({
      'type': 'snapshot',
      'offset': 0,
      'turn': 0,
      'tree': <String, Object?>{},
    });
    await rig.settle();
    rig.type('run it');
    await rig.settle();
    await rig.emit({
      'type': 'prompt',
      'item': {
        'key': 'c1',
        'kind': 'permission',
        'tool': 'bash',
        'input': {'command': 'make'},
        'choices': ['allow', 'allow-session', 'deny'],
      },
    });

    expect(rig.out.lines, contains('1) allow  2) deny'));
    expect(rig.out.lines.join('\n'), isNot(contains('allow-session')));

    rig.type('2');
    await rig.settle();

    final answers = rig.engine.sentOfType('answer');
    expect(answers, hasLength(1));
    expect(answers.single['key'], 'c1');
    expect(answers.single['text'], 'deny');
  });
}
