import 'package:kehai/kehai.dart';
import 'package:test/test.dart';

import '../support/grant_rpc_support.dart';
import '../support/rpc_support.dart';

void main() {
  test('Prefix answer', () async {
    final g = await GrantRig.start([
      [
        modelCall('b1', 'bash', '{"command":"dart test test/a_test.dart"}'),
        toolUse,
      ],
      [
        modelCall('b2', 'bash', '{"command":"dart test test/b_test.dart"}'),
        toolUse,
      ],
      textStep(['done']),
    ]);
    g.submit();
    final item = await g.prompt();
    expect((await g.answer(item, 'allow-session', prefix: 2))['type'], 'reply');
    await g.settled();

    expect(g.rig.ofType('prompt'), hasLength(1));
    final grant = g.grants.installed.single as PrefixGrant;
    expect(grant.exact, isFalse);
    expect(grant.words, ['dart', 'test']);
  });

  test('Whole-command answer is exact', () async {
    final g = await GrantRig.start([
      [modelCall('b1', 'bash', '{"command":"dart test"}'), toolUse],
      [
        modelCall('b2', 'bash', '{"command":"dart test test/a_test.dart"}'),
        toolUse,
      ],
      textStep(['done']),
    ]);
    g.submit();
    final first = await g.prompt();
    expect(
      (await g.answer(first, 'allow-session', prefix: 2))['type'],
      'reply',
    );
    final second = await g.prompt(1);

    expect((g.grants.installed.single as PrefixGrant).exact, isTrue);
    expect((second['input']! as Map)['command'], 'dart test test/a_test.dart');
    await g.answer(second, 'deny');
    await g.settled();
  });

  test('Prefix too long', () async {
    final g = await GrantRig.start([
      [
        modelCall('b1', 'bash', '{"command":"dart test test/a_test.dart"}'),
        toolUse,
      ],
      textStep(['done']),
    ]);
    g.submit();
    final item = await g.prompt();
    final refused = await g.answer(item, 'allow-session', prefix: 5);

    expect(refused['type'], 'error');
    expect(refused['message'], 'prefix must be 2-3 words');
    expect(g.rig.ofType('withdraw'), isEmpty);
    expect((await g.answer(item, 'deny'))['type'], 'reply');
    await g.settled();
  });
}
