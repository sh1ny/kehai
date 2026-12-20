import 'package:kehai/kehai.dart';
import 'package:test/test.dart';

import '../support/grant_support.dart';

void main() {
  late GrantHarness h;
  setUp(() async => h = await GrantHarness.create());

  Future<PromptItem> prompt(String command) async {
    final pending = h.gate.check(h.stageBash('b1', command), CancelToken());
    final item = await h.nextPrompt();
    h.answer(item, 'deny');
    await pending;
    return item;
  }

  test('Unquoted backslash', () async {
    expect(tokenizeSimple(r'dart te\st example.dart'), isNull);
    final item = await prompt(r'dart te\st example.dart');
    expect(item.choices, ['allow', 'deny']);
    expect(item.grant, isNull);
  });

  test('Options only', () async {
    final item = await prompt('rm -rf build');
    expect(item.grant?['argv'], ['rm', '-rf', 'build']);
    expect(item.grant?['proposed'], 3);
  });
}
