import 'package:kehai/kehai.dart';
import 'package:test/test.dart';

import '../../support/selection_support.dart';

void main() {
  test('Select between exchanges', () async {
    final rig = await SelectionRig.create([
      textOnly('one'),
      textOnly('two'),
    ], effort: 'low');
    addTearDown(rig.close);

    await rig.run('r1', 'first');
    final selected = rig.driver.select(setEffort: true, effort: 'high');
    expect(selected, isA<SelectAccepted>());
    await rig.run('r2', 'second');

    expect(rig.sentEfforts, ['low', 'high']);
    expect([for (final s in rig.steps) s['effort']], ['low', 'high']);
  });

  test('Select is not carried across a restart', () async {
    final first = await SelectionRig.create([textOnly('one')], effort: 'low');
    first.driver.select(setEffort: true, effort: 'high');
    await first.run('r1', 'first');
    expect(first.sentEfforts, ['high']);
    await first.close();

    // A new engine run resolves its effort from configuration again: the
    // earlier select is not part of the session.
    const config = UserConfig(effort: 'low');
    final second = await SelectionRig.create(
      [textOnly('two')],
      effort: config.effort,
      config: config,
    );
    addTearDown(second.close);
    await second.run('r2', 'second');
    expect(second.sentEfforts, ['low']);
  });
}
