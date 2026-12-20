import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/grant_rpc_support.dart';
import '../support/rpc_support.dart';
import '../support/session_support.dart';

void main() {
  test('Directory reached through a link', () async {
    final root = Directory((await tempDir()).resolveSymbolicLinksSync());
    final real = Directory(p.join(root.path, 'srv', 'src', 'kehai'))
      ..createSync(recursive: true);
    Directory(p.join(root.path, 'home', 'u')).createSync(recursive: true);
    final link = Link(p.join(root.path, 'home', 'u', 'kehai'))
      ..createSync(real.path);
    final g = await GrantRig.start([
      [modelCall('b1', 'bash', '{"command":"dart test test/a.dart"}'), toolUse],
      textStep(['done']),
    ], workspace: Directory(link.path));
    g.submit();
    final item = await g.prompt();

    final grant = item['grant']! as Map<String, Object?>;
    expect(grant['directory'], real.path);
    await g.answer(item, 'deny');
    await g.settled();
  });
}
