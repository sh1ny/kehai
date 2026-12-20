import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/grant_support.dart';

void main() {
  late GrantHarness h;
  setUp(() async => h = await GrantHarness.create());

  test('Granted and covered rg calls', () async {
    final item = await h.grantCommand('b1', 'rg todo --sort path lib');
    expect(item.grant?['proposed'], 2);
    await h.bash('b2', 'rg todo --sort path test');

    final rg = p.join(h.bin.path, p.basename(h.program('rg')));
    expect(h.starts.map((s) => [s.executable, ...s.args]), [
      [rg, '--no-config', 'todo', '--sort', 'path', 'lib'],
      [rg, '--no-config', 'todo', '--sort', 'path', 'test'],
    ]);
    expect(h.permission('b1'), containsPair('scope', 'session'));
    expect(h.permission('b1'), containsPair('by', 'answer'));
    expect(h.permission('b2'), containsPair('by', 'session'));
    expect(h.permission('b2')['grant'], containsPair('id', 'g-1'));
  });

  test('Prefix covers arguments, run directly', () async {
    await h.grantCommand('b1', 'dart test a.dart');
    await h.bash('b2', 'dart test -r expanded');

    expect(h.promptCount, 1);
    expect(
      h.starts.last.executable,
      p.join(h.bin.path, p.basename(h.program('dart'))),
    );
    expect(h.starts.last.args, ['test', '-r', 'expanded']);
    expect(h.starts.last.cwd, h.workspace.path);
  });
}
