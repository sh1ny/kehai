import 'package:kehai/kehai.dart';
import 'package:test/test.dart';

import '../../support/selection_support.dart';

void main() {
  test('Select during an exchange', () async {
    late SelectionRig rig;
    rig = await SelectionRig.create(
      [
        [callOf('c1', 'read', '{"path":"a.txt"}'), toolUse],
        textOnly('second step'),
        textOnly('next exchange'),
      ],
      effort: 'medium',
      tools: {
        'read': HookTool((_) async {
          // Arrives before the exchange's second step.
          expect(
            rig.driver.select(setEffort: true, effort: 'high'),
            isA<SelectAccepted>(),
          );
        }),
      },
    );
    addTearDown(rig.close);

    await rig.run('r1', 'first');
    await rig.run('r2', 'second');

    expect(rig.sentEfforts, ['medium', 'medium', 'high']);
    expect(
      [for (final s in rig.steps) s['effort']],
      ['medium', 'medium', 'high'],
    );
  });
}
