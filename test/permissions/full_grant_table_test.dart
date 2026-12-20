import 'package:kehai/kehai.dart';
import 'package:test/test.dart';

import '../support/grant_support.dart';

void main() {
  test('Full table and an ineligible prompt', () async {
    final h = await GrantHarness.create(posixShell: false);
    h.fill(maxSessionGrants);
    final done = h.bash('b1', 'Get-ChildItem test');
    final item = await h.nextPrompt();
    expect(item.choices, ['allow', 'deny']);
    expect(item.grant, isNull);
    h.answer(item, 'deny');
    await done;
  });

  test('Table filled while the prompt was open', () async {
    final h = await GrantHarness.create();
    h.fill(maxSessionGrants - 1);
    final done = h.bash('b1', 'dart test a.dart');
    final item = await h.nextPrompt();
    expect(item.grant, isNot(contains('table')));
    h.fill(1);
    expect(h.answer(item, 'allow-session', prefix: 2), isNull);
    await done;

    expect(h.permission('b1'), containsPair('scope', 'once'));
    expect(h.permission('b1'), containsPair('reason', grantTableFullReason));
    expect(h.starts, hasLength(1));
    // The client shows this notice for a `scope: once` grant record.
    expect(grantTableFullNotice, 'grant table full: allowed once');
  });
}
