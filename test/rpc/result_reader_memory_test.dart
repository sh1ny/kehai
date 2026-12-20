import 'package:test/test.dart';

import '../support/fake_provider.dart';
import '../support/result_read_support.dart';
import '../support/rpc_support.dart';

const _chunk = 64 * 1024;

// engine-rpc → Result reader memory.
void main() {
  test('Line far over the cap', () async {
    // The stored result stands for the 50 MiB line; its source makes the
    // bytes as asked, so the test needs no 50 MiB file.
    final opener = TestOpener(
      (inner, _) => TestChunks(EndlessChunks(inner, 50 * 1024 * 1024)),
    );
    final rig = await rpcRig(
      FakeProvider.steps(const []),
      openResult: opener.call,
    );
    await rig.nextOfType('snapshot');
    final handle = await seedLines(rig, ['stand-in']);

    sendRead(rig, 'p1', handle, from: 1, lines: 1);

    final reply = await rig.answerTo('p1');
    expect(reply['cut'], true);
    expect(reply['lines'], ['a' * 65532]);
    final source = opener.opened.single;
    expect(source.largestAsk, lessThanOrEqualTo(_chunk));
    // The cut prefix plus one chunk of the line, never the rest of it.
    expect(source.delivered, lessThanOrEqualTo(65532 + _chunk));
  });
}
