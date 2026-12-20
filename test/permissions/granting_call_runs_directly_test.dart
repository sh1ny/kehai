import 'package:kehai/kehai.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/grant_support.dart';

void main() {
  test('Granting call runs directly', () async {
    final h = await GrantHarness.create();
    await h.grantCommand('b1', 'dart test a.dart');

    expect(h.permission('b1')['scope'], 'session');
    expect(h.starts, hasLength(1));
    expect(
      h.starts.single.executable,
      p.join(h.bin.path, p.basename(h.program('dart'))),
    );
    expect(h.starts.single.args, ['test', 'a.dart']);
    expect(h.starts.single.cwd, h.workspace.path);
  });

  test('Table full', () async {
    var shadow = false;
    late GrantHarness h;
    h = await GrantHarness.create(
      seams: ToolRuntimeSeams(
        beforeRunning: (key) async {
          if (shadow) h.shadow('dart');
        },
      ),
    );
    h.fill(maxSessionGrants);

    await h.grantCommand('b1', 'dart test a.dart');
    expect(h.permission('b1'), {
      'decision': 'allow',
      'by': 'answer',
      'scope': 'once',
      'reason': grantTableFullReason,
      'target': h.workspace.path,
    });
    expect(h.starts.single.args, ['test', 'a.dart']);

    shadow = true;
    final done = h.bash('b2', 'dart test b.dart');
    final item = await h.nextPrompt();
    expect(h.answer(item, 'allow-session', prefix: 2), isNull);
    expect(await done, contains(programChangedRefusal));
    expect(h.permission('b2')['scope'], 'once');
    expect(h.starts, hasLength(1));
  });
}
