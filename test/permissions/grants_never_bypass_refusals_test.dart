import 'dart:io';

import 'package:kehai/kehai.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/grant_support.dart';

final class _DenyBash implements CallStage {
  @override
  Future<StageOutcome> check(StageCall call, CancelToken cancel) async =>
      call.tool == 'bash' && call.input['command'] == 'dart test b.dart'
      ? const StageOutcome.deny('blocked by hook', record: {'decision': 'deny'})
      : const StageOutcome.proceed();
}

void main() {
  test('Yolo and a grant', () async {
    final h = await GrantHarness.create(yolo: true);
    await h.bash('b1', 'dart test a.dart');
    expect(h.promptCount, 0);
    expect(h.permission('b1'), {'decision': 'allow', 'by': 'yolo'});
    expect(h.grants.installed, isEmpty);
  });

  test('Yolo with a matching user rule', () async {
    final h = await GrantHarness.create(
      yolo: true,
      config: const UserConfig(
        allow: [
          AllowRule('bash', ['dart', 'test']),
        ],
      ),
    );
    await h.bash('b1', 'dart test a.dart');
    expect(h.promptCount, 0);
    expect(h.permission('b1')['by'], 'user');
    expect(h.starts.single.args, ['test', 'a.dart']);
  });

  test('Credential file', () async {
    final h = await GrantHarness.create();
    // Outside the workspace, so reading it prompts.
    final data = Directory(p.join(h.root.path, 'data'))..createSync();
    File(p.join(data.path, 'auth.json')).writeAsStringSync('{}');
    await h.grantPath('r1', 'read', '../data/auth.json');
    expect(h.grants.installed, hasLength(1));
    // The same path now leads to the Kehai home's credential file.
    File(p.join(h.home.path, 'auth.json')).writeAsStringSync('{}');
    data.renameSync('${data.path}-old');
    Link(data.path).createSync(h.home.path);

    final out = await h.file('r2', 'read', '../data/auth.json');
    expect(out, contains('credential files are not readable by tools'));
    expect(h.permission('r2'), {
      'decision': 'deny',
      'by': 'builtin',
      'rule': 'credential',
    });
    expect(h.fileTool.runs, 1);
  });

  test('Hook denies a covered call', () async {
    final h = await GrantHarness.create(hooks: _DenyBash());
    await h.grantCommand('b1', 'dart test a.dart');
    final out = await h.bash('b2', 'dart test b.dart');
    expect(out, contains('blocked by hook'));
    expect(h.node('b2')['permission'], isNull);
    expect(h.starts, hasLength(1));
  });
}
