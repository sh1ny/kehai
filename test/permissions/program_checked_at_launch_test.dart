import 'dart:io';

import 'package:kehai/kehai.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/fake_bin.dart';
import '../support/grant_support.dart';

void main() {
  late GrantHarness h;
  Future<void> Function() before = () async {};

  setUp(() async {
    before = () async {};
    h = await GrantHarness.create(
      seams: ToolRuntimeSeams(beforeRunning: (key) => before()),
    );
  });

  test('Program changes after approval', () async {
    await h.grantCommand('b1', 'dart test a.dart');
    before = () async => h.shadow('dart');
    final out = await h.bash('b2', 'dart test b.dart');

    expect(out, contains(programChangedRefusal));
    expect(h.permission('b2')['by'], 'session');
    expect(h.starts, hasLength(1));
  });

  test('Earlier candidate with the same canonical program', () async {
    await h.grantCommand('b1', 'dart test a.dart');
    final link = p.join(h.pre.path, 'dart');
    before = () async => Link(link).createSync(h.program('dart'));
    await h.bash('b2', 'dart test b.dart');

    expect(h.starts, hasLength(2));
    expect(h.starts.last.executable, link);
    expect(h.starts.last.args, ['test', 'b.dart']);
  }, skip: fileLinksSkip);

  test('Link retargeted after approval', () async {
    final a = fakeBin(Directory(p.join(h.root.path, 'sdk-a')), ['dart']);
    final b = fakeBin(Directory(p.join(h.root.path, 'sdk-b')), ['dart']);
    File(p.join(h.bin.path, 'dart')).deleteSync();
    final link = Link(p.join(h.bin.path, 'dart'))
      ..createSync(p.join(a.path, 'dart'));
    await h.grantCommand('b1', 'dart test a.dart');
    expect(
      h.permission('b1')['grant'],
      containsPair('program', p.join(a.path, 'dart')),
    );

    before = () async => link.updateSync(p.join(b.path, 'dart'));
    final out = await h.bash('b2', 'dart test b.dart');

    expect(out, contains(programChangedRefusal));
    expect(h.starts, hasLength(1));
  }, skip: fileLinksSkip);

  test('Directory replaced after approval', () async {
    await h.grantCommand('b1', 'dart test a.dart');
    final outside = Directory(p.join(h.root.path, 'outside'))..createSync();
    before = () async {
      final x = p.join(h.workspace.path, 'packages', 'x');
      Directory(x).renameSync('$x-old');
      Link(x).createSync(outside.path);
    };
    final out = await h.bash('b2', 'dart test b.dart', cwd: 'packages/x');

    expect(out, contains(directoryChangedRefusal));
    expect(h.permission('b2')['by'], 'session');
    expect(h.starts, hasLength(1));
  });
}
