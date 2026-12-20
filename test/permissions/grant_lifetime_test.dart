import 'package:test/test.dart';

import '../support/grant_support.dart';

void main() {
  test('Resume asks again', () async {
    final h = await GrantHarness.create();
    h.put('lib/a.dart');
    await h.grantPath('w1', 'write', 'lib/a.dart');
    await h.file('w2', 'write', 'lib/a.dart');
    expect(h.permission('w2')['by'], 'session');
    expect(h.promptCount, 1);

    final again = await GrantHarness.create(reopen: h);
    final done = again.file('w3', 'write', 'lib/a.dart');
    final item = await again.nextPrompt();
    expect(item.tool, 'write');
    again.answer(item, 'deny');
    await done;
    expect(again.permission('w3'), {'decision': 'deny', 'by': 'answer'});
  });

  test('Rewind clears grants', () async {
    final h = await GrantHarness.create();
    await h.nextTurn();
    await h.grantCommand('b1', 'dart test a.dart');
    expect(h.grants.installed, hasLength(1));

    await h.writer.rewind(0);
    await pumpEventQueue();
    await h.nextTurn();
    final done = h.bash('b2', 'dart test b.dart');
    final item = await h.nextPrompt();
    expect(item.input['command'], 'dart test b.dart');
    h.answer(item, 'deny');
    await done;
    expect(h.grants.installed, isEmpty);
  });
}
