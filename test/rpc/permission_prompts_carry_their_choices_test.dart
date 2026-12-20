import 'package:test/test.dart';

import '../support/grant_rpc_support.dart';
import '../support/rpc_support.dart';

void main() {
  test('Prefix grant offered', () async {
    final g = await GrantRig.start([
      [
        modelCall('b1', 'bash', '{"command":"dart test test/a_test.dart"}'),
        toolUse,
      ],
      textStep(['done']),
    ]);
    g.submit();
    final item = await g.prompt();

    expect(item['choices'], ['allow', 'allow-session', 'deny']);
    expect(item['grant'], {
      'kind': 'prefix',
      'argv': ['dart', 'test', 'test/a_test.dart'],
      'proposed': 2,
      'program': g.program('dart'),
      'directory': g.workspace.path,
    });
    expect((await g.answer(item, 'deny'))['type'], 'reply');
    await g.settled();
  });

  test('No grant for a chained command', () async {
    final g = await GrantRig.start([
      [
        modelCall('b1', 'bash', '{"command":"dart format . && dart test"}'),
        toolUse,
      ],
      textStep(['done']),
    ]);
    g.submit();
    final item = await g.prompt();

    expect(item['choices'], ['allow', 'deny']);
    expect(item.containsKey('grant'), isFalse);
    await g.answer(item, 'deny');
    await g.settled();
  });
}
