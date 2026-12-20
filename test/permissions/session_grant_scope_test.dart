import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/grant_support.dart';

void main() {
  late GrantHarness h;
  setUp(() async => h = await GrantHarness.create());

  Future<void> prompted(String command) async {
    await h.grantCommand('b1', 'dart test a.dart');
    final done = h.bash('b2', command);
    final item = await h.nextPrompt();
    expect(item.input['command'], command);
    h.answer(item, 'deny');
    await done;
    expect(h.permission('b2'), {'decision': 'deny', 'by': 'answer'});
  }

  test('Prefix covers arguments', () async {
    await h.grantCommand('b1', 'dart test test/a_test.dart');
    await h.bash('b2', 'dart test test/b_test.dart');

    expect(h.promptCount, 1);
    expect(h.permission('b2')['by'], 'session');
    expect(
      h.starts.last.executable,
      p.join(h.bin.path, p.basename(h.program('dart'))),
    );
    expect(h.starts.last.args, ['test', 'test/b_test.dart']);
    expect(h.starts.last.cwd, h.workspace.path);
  });

  test('Another directory in the workspace', () async {
    await h.grantCommand('b1', 'dart test a.dart');
    await h.bash('b2', 'dart test b.dart', cwd: 'packages/x');

    expect(h.promptCount, 1);
    expect(h.permission('b2')['by'], 'session');
    expect(h.starts.last.cwd, p.join(h.workspace.path, 'packages', 'x'));
  });

  test(
    'Chained command not covered',
    () => prompted('dart test && curl example.com'),
  );

  test('Pipe not covered', () => prompted('dart test | tee log.txt'));

  test('Redirection not covered', () => prompted('dart test > out.txt'));

  test('Substitution not covered', () => prompted(r'dart test $(cat list)'));

  test('Program resolves elsewhere', () async {
    await h.grantCommand('b1', 'dart test a.dart');
    h.shadow('dart');
    final done = h.bash('b2', 'dart test b.dart');
    final item = await h.nextPrompt();
    expect(item.input['command'], 'dart test b.dart');
    h.answer(item, 'deny');
    await done;
  });

  test('Other file not covered', () async {
    h.put('lib/a.dart');
    h.put('lib/b.dart');
    await h.grantPath('e1', 'edit', 'lib/a.dart');
    final done = h.file('e2', 'edit', 'lib/b.dart');
    final item = await h.nextPrompt();
    expect(item.input['path'], 'lib/b.dart');
    h.answer(item, 'deny');
    await done;
  });
}
