import 'package:test/test.dart';

import 'selection_rig.dart';

void main() {
  test('Old status after a switch', () {
    final rig = SteerRig()..hello();
    rig.status(compactionOf(used: 5000), selection: 4);

    rig.status(compactionOf(used: 7000), selection: 3, offset: 9500);

    expect(rig.statusDrawn(), contains('5000 estimated / 400000'));
    expect(rig.model.statusText, isNot(contains('7000')));
  });

  test('Select reply before an old status', () {
    final rig = SteerRig()..hello(model: astra);
    rig.status(compactionOf(used: 5000), selection: 3);
    rig.pickModel(sol);
    rig.accept(
      model: sol,
      selection: 4,
      offset: 9400,
      compaction: compactionOf(used: 5000, window: 272000),
    );

    rig.status(compactionOf(used: 5000), selection: 3, offset: 9400);

    final drawn = rig.statusDrawn();
    expect(drawn, contains(sol));
    expect(drawn, contains('5000 estimated / 272000'));
  });

  test('Older status of the same selection', () {
    final rig = SteerRig()..hello();
    rig.status(compactionOf(used: 5000), selection: 4, offset: 9400);

    rig.status(compactionOf(used: 4000), selection: 4, offset: 9000);

    expect(rig.statusDrawn(), contains('5000 estimated / 400000'));
  });
}
