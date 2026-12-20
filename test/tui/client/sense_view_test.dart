import 'package:kehai/src/tui/model/client_model.dart';
import 'package:test/test.dart';

import 'selection_rig.dart';

/// Step 7 admitted [tokens] tokens of block text, under [cap] when given.
void _step7(SteerRig rig, int tokens, {int? cap}) =>
    rig.update('body/steps/s-7', {
      'exchange': 'x-00000001',
      'state': 'completed',
      'sensorium': {
        'text': 'cwd /home/dev/projects/kehai\nbranch main',
        'tokens': tokens,
        'maxTokens': ?cap,
        'mode': 'full',
        'folds': <String>[],
        'source': 'live',
      },
    });

List<String> _sense(SteerRig rig) {
  rig.command('sense');
  final open = rig.model.overlay! as CommandOverlay;
  expect(open.name, 'sense');
  return open.lines;
}

void main() {
  test('Latest admitted block', () {
    final rig = SteerRig();
    _step7(rig, 812, cap: 2000);

    final lines = _sense(rig);

    expect(lines, contains('admitted for step 7'));
    expect(lines.join('\n'), contains('812 / 2000 tokens'));
    expect(
      lines,
      containsAllInOrder(['cwd /home/dev/projects/kehai', 'branch main']),
    );
    expect(
      rig.frame().texts(RowKind.transcript),
      contains('admitted for step 7'),
    );
  });

  test('Cap changed before a resume', () {
    final rig = SteerRig();
    rig.hello(cap: 1000, resumed: true);
    _step7(rig, 1800, cap: 2000);

    final text = _sense(rig).join('\n');

    expect(text, contains('1800 / 2000 tokens'));
    expect(text, contains('current cap 1000'));
  });

  test('Block from before the cap was recorded', () {
    final rig = SteerRig();
    rig.hello(cap: 2000);
    _step7(rig, 812);

    final lines = _sense(rig);

    expect(lines, contains('812 tokens'));
    expect(lines.join('\n'), isNot(contains('812 /')));
    expect(lines.join('\n'), isNot(contains('current cap')));
  });

  test('No block yet', () {
    final rig = SteerRig();

    expect(_sense(rig), ['no sensorium block admitted yet']);
  });
}
