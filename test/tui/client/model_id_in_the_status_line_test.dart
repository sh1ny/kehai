import 'package:test/test.dart';

import 'selection_rig.dart';

void main() {
  test('Long ids cut at 60 columns', () {
    final shared = 'gpt-${'x' * 36}';
    final a = '$shared${'y' * 38}-a';
    final b = '$shared${'y' * 38}-b';
    expect([a.length, b.length], [80, 80]);
    final rig = SteerRig(columns: 60)..hello(model: a, models: [a, b]);
    final before = rig.statusDrawn();
    expect(before, contains('…'));
    expect(before, contains('-a · medium'));
    rig.pickModel(b);
    rig.write('fix it');

    rig.enter();
    rig.accept(model: b);
    expect(rig.submits, isEmpty);

    final after = rig.statusDrawn();
    expect(after, contains('…'));
    expect(after, contains('-b · medium'));
    expect(after.length, lessThanOrEqualTo(60));
    expect(rig.submitted, ['fix it']);
  });

  test('Ids that no cut separates', () {
    final a = '${'a' * 59}x${'a' * 60}';
    final b = '${'a' * 59}y${'a' * 60}';
    expect([a.length, b.length], [120, 120]);

    final rig = SteerRig(columns: 60)..hello(model: b, models: [a, b]);

    expect(rig.statusDrawn(), startsWith('model 2 of 2 · medium'));
  });
}
