import 'dart:convert';

import 'package:test/test.dart';

import '../support/fake_provider.dart';
import '../support/result_read_support.dart';
import '../support/rpc_support.dart';

// engine-rpc → Result line decoding.
void main() {
  late RpcRig rig;
  late TestOpener opener;

  Future<void> start([TestOpener? with_]) async {
    opener = with_ ?? TestOpener();
    rig = await rpcRig(FakeProvider.steps(const []), openResult: opener.call);
    await rig.nextOfType('snapshot');
  }

  test('Malformed bytes between valid lines', () async {
    await start();
    final bytes = [
      ...utf8.encode('ok\n'),
      0x61,
      0xFF,
      0x62,
      0x0A,
      ...utf8.encode('done\n'),
    ];
    final handle = await seedResult(rig, bytes);

    sendRead(rig, 'p1', handle);

    expect((await rig.answerTo('p1'))['lines'], ['ok', 'a\u{FFFD}b', 'done']);
    expect(storedBytes(rig, handle), bytes);
  });

  test('Character across the cut', () async {
    await start();
    // Brackets and quotes take 4 bytes; the character would end at 65,538.
    const char = '\u{1F600}';
    final line = '${'a' * 65530}${char}tail';
    final bytes = utf8.encode('$line\n');
    final handle = await seedResult(rig, bytes);

    sendRead(rig, 'p1', handle, from: 1, lines: 1);

    final reply = await rig.answerTo('p1');
    expect(reply['lines'], ['a' * 65530]);
    expect(reply['cut'], true);
    expect(storedBytes(rig, handle), bytes);
  });

  test('CRLF split across chunks', () async {
    await start(TestOpener((inner, _) => TestChunks(inner, shortAt: (1, 4))));
    final bytes = utf8.encode('one\r\ntwo\r\n');
    final handle = await seedResult(rig, bytes);

    sendRead(rig, 'p1', handle);

    final reply = await rig.answerTo('p1');
    expect(reply['lines'], ['one', 'two']);
    expect(encodedLinesSize(reply), utf8.encode('["one","two"]').length);
    expect(opener.opened.single.reads, greaterThan(1), reason: 'split read');
    expect(storedBytes(rig, handle), bytes);
  });

  test('Standalone CR kept', () async {
    await start();
    final bytes = utf8.encode('50%\r100%\nend\r');
    final handle = await seedResult(rig, bytes);

    sendRead(rig, 'p1', handle);

    final reply = await rig.answerTo('p1');
    expect(reply['lines'], ['50%\r100%', 'end\r']);
    expect(
      encodedLinesSize(reply),
      utf8.encode(r'["50%\r100%","end\r"]').length,
    );
  });

  test('Character across a chunk boundary', () async {
    await start();
    const char = '\u20AC';
    final bytes = utf8.encode('${'a' * 65533}\n$char\n');
    expect(utf8.encode(char), hasLength(3));
    final handle = await seedResult(rig, bytes);

    sendRead(rig, 'p1', handle, from: 2, lines: 1);

    final reply = await rig.answerTo('p1');
    expect(reply['lines'], [char]);
    expect([reply['from'], reply['last'], reply['cut']], [2, 2, false]);
  });
}
