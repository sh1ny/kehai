import 'package:kehai/kehai.dart';
import 'package:test/test.dart';

import '../support/grant_support.dart';

void main() {
  test('Table fills while prompts are open', () async {
    final h = await GrantHarness.create();
    h.fill(maxSessionGrants - 1);

    final first = h.bash('b1', 'dart test a.dart');
    final second = h.bash('b2', 'git status --short');
    final a = await h.nextPrompt();
    final b = await h.nextPrompt();
    expect(h.answer(a, 'allow-session', prefix: 2), isNull);
    expect(h.answer(b, 'allow-session', prefix: 2), isNull);
    await Future.wait([first, second]);

    expect(h.permission('b1')['scope'], 'session');
    expect(h.permission('b2'), containsPair('scope', 'once'));
    expect(h.permission('b2'), containsPair('reason', grantTableFullReason));
    expect(h.grants.installed, hasLength(maxSessionGrants));
    expect(h.grants.reserved, 0);
  });
}
