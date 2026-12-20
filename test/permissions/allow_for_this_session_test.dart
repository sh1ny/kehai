import 'dart:io';

import 'package:kehai/kehai.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/grant_support.dart';

void main() {
  test('Target moved while the prompt was open', () async {
    final h = await GrantHarness.create();
    h.put('lib/a.dart');
    final outside = Directory(p.join(h.root.path, 'elsewhere'))..createSync();
    File(p.join(outside.path, 'a.dart')).writeAsStringSync('y\n');

    final done = h.file('w1', 'write', 'lib/a.dart');
    final item = await h.nextPrompt();
    expect(item.choices, contains('allow-session'));
    // lib/a.dart now resolves elsewhere: its directory became a link.
    Directory(p.join(h.workspace.path, 'lib'))
        .renameSync(p.join(h.workspace.path, 'lib-old'));
    Link(p.join(h.workspace.path, 'lib')).createSync(outside.path);
    expect(h.answer(item, 'allow-session'), isNull);
    expect(await done, contains(targetMovedRefusal));
    expect(h.fileTool.runs, 0);
    expect(h.grants.installed, isEmpty);
    expect(h.grants.reserved, 0);
  });

  test('PowerShell offers no bash session grant', () async {
    final h = await GrantHarness.create(posixShell: false);
    final done = h.bash('b1', 'Get-ChildItem test');
    final item = await h.nextPrompt();
    expect(item.choices, ['allow', 'deny']);
    expect(item.grant, isNull);
    h.answer(item, 'deny');
    await done;
  });

  test('File grant on Windows', () async {
    final h = await GrantHarness.create(posixShell: false);
    final done = h.file('w1', 'write', 'lib/a.dart');
    final item = await h.nextPrompt();
    expect(item.choices, ['allow', 'allow-session', 'deny']);
    h.answer(item, 'deny');
    await done;
  });

  test('Program inside the workspace', () async {
    final h = await GrantHarness.create(programs: const []);
    final inner = h.put('tool/run-tool', '#!/bin/sh\n');
    Process.runSync('chmod', ['755', inner.path]);
    Link(p.join(h.bin.path, 'run-tool')).createSync(inner.path);

    final done = h.bash('b1', 'run-tool test');
    final item = await h.nextPrompt();
    expect(item.choices, ['allow', 'deny']);
    expect(item.grant, isNull);
    h.answer(item, 'deny');
    await done;
  }, skip: fileLinksSkip);

  test('Program containing a path separator', () async {
    final h = await GrantHarness.create();
    h.put('tool/run.sh', '#!/bin/sh\n');
    final done = h.bash('b1', 'tool/run.sh test');
    final item = await h.nextPrompt();
    expect(item.choices, ['allow', 'deny']);
    expect(item.grant, isNull);
    h.answer(item, 'deny');
    await done;
  });
}
