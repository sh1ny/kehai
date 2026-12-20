import 'dart:convert';
import 'dart:io';

import 'package:kehai/kehai.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/fake_provider.dart';
import '../support/result_read_support.dart';
import '../support/rpc_support.dart';

// result-store → Immutable full-result bytes.
void main() {
  test('Overlong line cut for an RPC read', () async {
    final rig = await rpcRig(FakeProvider.steps(const []));
    await rig.nextOfType('snapshot');
    final bytes = utf8.encode('${'a' * (200 * 1024)}\nsecond\n');
    final handle = await seedResult(rig, bytes);
    final stored = resolveHandle(
      rig.writer.tree,
      rig.writer.sessionDir,
      handle,
    );
    final file = File(
      p.join(rig.writer.sessionDir.path, 'results', stored.descriptor.sha256),
    );
    Future<String> page() =>
        readMore(stored.file, stored.descriptor, from: 1, lines: 2);
    Future<String> composed() => composeResult(
      'bash',
      ResultStatus.ok,
      'echo',
      stored.descriptor,
      stored.file,
    );
    final pageBefore = await page();
    final composedBefore = await composed();

    sendRead(rig, 'q1', handle, from: 1, lines: 1);
    final reply = await rig.answerTo('q1');

    expect(reply['type'], 'reply');
    expect(reply['cut'], isTrue);
    expect((reply['lines']! as List).single, 'a' * 65532);
    expect(file.readAsBytesSync(), bytes);
    expect(await page(), pageBefore);
    expect(await composed(), composedBefore);
  });
}
