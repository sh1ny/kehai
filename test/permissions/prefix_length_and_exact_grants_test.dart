import 'package:kehai/kehai.dart';
import 'package:test/test.dart';

import '../support/grant_support.dart';

void main() {
  late GrantHarness h;
  setUp(() async => h = await GrantHarness.create());

  Future<void> prompted(String id, String command) async {
    final done = h.bash(id, command);
    final item = await h.nextPrompt();
    expect(item.input['command'], command);
    h.answer(item, 'deny');
    await done;
  }

  test('Bare operand', () async {
    final pending = h.gate.check(h.stageBash('b1', 'rm build'), CancelToken());
    final item = await h.nextPrompt();
    expect(item.grant?['argv'], ['rm', 'build']);
    expect(item.grant?['proposed'], 2);
    h.answer(item, 'deny');
    await pending;
  });

  test('Exact grant', () async {
    await h.grantCommand('b1', 'rm -rf build');
    expect(h.permission('b1')['grant'], containsPair('match', 'exact'));
    await prompted('b2', 'rm -rf build /');
  });

  test('Exact and prefix grants of the same words', () async {
    await h.grantCommand('b1', 'dart test');
    expect(h.permission('b1')['grant'], containsPair('match', 'exact'));
    await prompted('b2', 'dart test a.dart');
  });
}
