import 'package:test/test.dart';

import 'selection_rig.dart';

void main() {
  test('Unknown capacity', () {
    final rig = SteerRig()..hello();

    rig.status(compactionOf(used: 12000, window: null));

    expect(rig.statusDrawn(), contains('12000 estimated / unknown'));
  });

  test('Usage unknown after compaction', () {
    final rig = SteerRig()..hello();

    rig.status(compactionOf(quality: 'unknown compacted usage'));

    expect(rig.statusDrawn(), contains('usage unknown / 400000'));
  });

  test('Estimated usage', () {
    final rig = SteerRig()..hello();

    rig.status(compactionOf(used: 12000));

    expect(rig.statusDrawn(), contains('12000 estimated / 400000'));
  });

  test('Narrow terminal', () {
    final rig = SteerRig(columns: 120)
      ..hello(model: 'gpt-5', effort: 'low', models: ['gpt-5']);
    rig.status(compactionOf(used: 900, window: 8000));
    final wide = rig.statusDrawn();
    expect(wide, contains('session S-00000001'));
    expect(wide, contains('0 jobs'));

    rig.resize(40, 24);

    final narrow = rig.statusDrawn();
    expect(narrow, 'gpt-5 · low · 900 estimated / 8000');
    expect(narrow, isNot(contains('session')));
    expect(narrow, isNot(contains('jobs')));
  });
}
