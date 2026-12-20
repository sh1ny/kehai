import 'package:test/test.dart';

import '../../support/selection_support.dart';
import '../../support/session_support.dart';

void main() {
  test('Select before a launch in the same exchange', () async {
    final ws = await tempDir();
    writeRole(ws, 'worker');
    final launches = ChildLaunches();
    late SelectionRig rig;
    const agent = '{"role":"worker","prompt":"go"}';
    rig = await SelectionRig.create(
      [
        [callOf('c1', 'read', '{"path":"a.txt"}'), toolUse],
        [callOf('a1', 'agent', agent), toolUse],
        textOnly('done'),
        [callOf('a2', 'agent', agent), toolUse],
        textOnly('done again'),
      ],
      effort: 'medium',
      workspace: ws,
      tools: {
        'agent': launches.tool,
        'read': HookTool((_) async {
          rig.driver.select(setEffort: true, effort: 'high');
        }),
      },
    );
    addTearDown(rig.close);

    await rig.run('r1', 'first');
    await rig.run('r2', 'second');

    expect(launches.argv, hasLength(2));
    expect(launches.valueOf(0, '--effort'), 'medium');
    expect(launches.valueOf(1, '--effort'), 'high');
  });
}
