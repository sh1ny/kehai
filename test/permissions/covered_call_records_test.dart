import 'package:kehai/kehai.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/grant_support.dart';

void main() {
  test('Grant reused', () async {
    final h = await GrantHarness.create();
    h.put('lib/a.dart');
    await h.grantPath('w1', 'write', 'lib/a.dart');
    await h.file('w2', 'write', 'lib/a.dart');

    final target = p.join(h.workspace.path, 'lib', 'a.dart');
    expect(h.promptCount, 1);
    expect(h.fileTool.runs, 2);
    expect(h.permission('w2'), {
      'decision': 'allow',
      'by': 'session',
      'grant': {
        'id': 'g-1',
        'kind': 'path',
        'tool': 'write',
        'path': target,
        'call': callKey('w1'),
      },
      'target': target,
    });
  });

  test('Covered bash record', () async {
    final h = await GrantHarness.create();
    await h.grantCommand('b1', 'dart test a.dart');
    await h.bash('b2', 'dart test b.dart');

    expect(h.promptCount, 1);
    expect(h.permission('b2'), {
      'decision': 'allow',
      'by': 'session',
      'grant': {
        'id': 'g-1',
        'kind': 'prefix',
        'match': 'prefix',
        'prefix': ['dart', 'test'],
        'program': h.program('dart'),
        'root': h.workspace.path,
        'call': callKey('b1'),
      },
      'target': h.workspace.path,
    });
  });
}
