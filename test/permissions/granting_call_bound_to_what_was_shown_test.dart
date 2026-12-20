import 'dart:io';

import 'package:kehai/kehai.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/grant_support.dart';

void main() {
  test('Program changes while the prompt is open', () async {
    final h = await GrantHarness.create();
    final done = h.bash('b1', 'dart test a.dart');
    final item = await h.nextPrompt();
    expect(item.grant?['program'], h.program('dart'));
    h.shadow('dart');
    expect(h.answer(item, 'allow-session', prefix: 2), isNull);
    expect(await done, contains(programChangedRefusal));
    expect(h.permission('b1'), {
      'decision': 'deny',
      'by': 'answer',
      'answer': 'allow-session',
      'reason': programChangedRefusal,
    });
    expect(h.starts, isEmpty);
    expect(h.grants.installed, isEmpty);
    expect(h.grants.reserved, 0);
  });

  test('Directory changes while the prompt is open', () async {
    final h = await GrantHarness.create();
    final outside = Directory(p.join(h.root.path, 'other'))..createSync();
    final done = h.bash('b1', 'dart test a.dart', cwd: 'lib');
    final item = await h.nextPrompt();
    expect(item.grant?['directory'], p.join(h.workspace.path, 'lib'));
    Directory(p.join(h.workspace.path, 'lib'))
        .renameSync(p.join(h.workspace.path, 'lib-old'));
    Link(p.join(h.workspace.path, 'lib')).createSync(outside.path);
    expect(h.answer(item, 'allow-session', prefix: 2), isNull);
    expect(await done, contains(directoryChangedRefusal));
    expect(h.permission('b1')['reason'], directoryChangedRefusal);
    expect(h.starts, isEmpty);
    expect(h.grants.installed, isEmpty);
  });

  test('Malformed grant answer', () async {
    final h = await GrantHarness.create();
    final done = h.bash('b1', 'dart test a.dart');
    final item = await h.nextPrompt();
    expect(
      h.answer(item, 'allow-session', prefix: 1),
      'prefix must be 2-3 words',
    );
    expect(h.node('b1')['permission'], isNull);
    expect(h.grants.reserved, 0);
    // Still open: a later answer is taken.
    expect(h.answer(item, 'deny'), isNull);
    await done;
  });
}
