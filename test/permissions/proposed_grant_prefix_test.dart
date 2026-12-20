import 'package:kehai/kehai.dart';
import 'package:test/test.dart';

import '../support/grant_support.dart';

void main() {
  late GrantHarness h;
  setUp(() async => h = await GrantHarness.create());

  /// The `grant` item of the prompt for [command]; the prompt is denied.
  Future<Map<String, Object?>?> offered(String id, String command) async {
    final pending = h.gate.check(h.stageBash(id, command), CancelToken());
    final item = await h.nextPrompt();
    h.answer(item, 'deny');
    await pending;
    return item.grant;
  }

  test('Subcommand proposal', () async {
    final grant = await offered('b1', 'git commit -m "fix"');
    expect(grant?['argv'], ['git', 'commit', '-m', 'fix']);
    expect(grant?['proposed'], 2);
  });

  test('Two subcommand words', () async {
    final grant = await offered('b1', 'dart pub get --offline');
    expect(grant?['proposed'], 3);
  });

  test('Quoted subcommand', () async {
    final plain = await offered('b1', 'dart test example.dart');
    final quoted = await offered('b2', 'dart "test" example.dart');
    expect(plain?['proposed'], 2);
    expect(quoted?['argv'], ['dart', 'test', 'example.dart']);
    expect(quoted?['proposed'], 3);
  });

  test('Partly quoted word', () async {
    final grant = await offered('b1', 'dart te"st" example.dart');
    expect(grant?['argv'], ['dart', 'test', 'example.dart']);
    expect(grant?['proposed'], 3);
  });
}
