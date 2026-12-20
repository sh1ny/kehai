import 'package:test/test.dart';

import 'selection_rig.dart';

/// Step [key] of the running exchange, with [usage] when given.
void _step(SteerRig rig, String key, Map<String, Object?>? usage) =>
    rig.update('body/steps/$key', {
      'exchange': 'x-00000001',
      'state': 'completed',
      'text': 'answer $key',
      'usage': ?usage,
    });

String _transcript(SteerRig rig) =>
    rig.frame().texts(RowKind.transcript).join('\n');

void main() {
  test('Footer from usage', () {
    final rig = SteerRig();
    rig.start('go');
    _step(rig, 's-1', {'input': 1000, 'cachedInput': 200, 'output': 40});
    _step(rig, 's-2', {'input': 500, 'cachedInput': 0, 'output': 60});
    rig.at(rig.prompt.now + 3000);

    rig.end();

    final text = _transcript(rig);
    expect(
      text,
      contains('1500 input tokens · 200 cached · 100 output tokens'),
    );
    expect(text, contains('3s'));
    expect(text, isNot(contains(r'$')));
    expect(text, isNot(contains('cost')));
  });

  test('Usage missing', () {
    final rig = SteerRig();
    rig.start('go');
    _step(rig, 's-1', {'input': 1000, 'cachedInput': 0, 'output': 40});
    _step(rig, 's-2', null);

    rig.end();

    final text = _transcript(rig);
    expect(text, contains('usage unknown'));
    expect(text, isNot(contains('1000 input tokens')));
  });
}
