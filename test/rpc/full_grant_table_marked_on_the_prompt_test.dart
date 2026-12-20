import 'package:kehai/kehai.dart';
import 'package:test/test.dart';

import '../support/grant_rpc_support.dart';
import '../support/rpc_support.dart';

void main() {
  test('Prompt with a full table', () async {
    final grants = SessionGrants();
    for (var i = 0; i < maxSessionGrants - 1; i++) {
      grants
          .reserve(
            (id) =>
                PathGrant(id: id, call: 'c-$i', tool: 'read', path: '/f/$i'),
          )!
          .install();
    }
    final held = grants.reserve(
      (id) => PathGrant(id: id, call: 'c-held', tool: 'read', path: '/held'),
    )!;
    final g = await GrantRig.start([
      [modelCall('b1', 'bash', '{"command":"dart test test/a.dart"}'), toolUse],
      textStep(['done']),
    ], grants: grants);
    g.submit();
    final item = await g.prompt();

    expect(item['choices'], ['allow', 'allow-session', 'deny']);
    expect(item['grant'], containsPair('table', 'full'));
    await g.answer(item, 'deny');
    await g.settled();
    held.release();
  });
}
