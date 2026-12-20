import 'package:kehai/kehai.dart';
import 'package:test/test.dart';

import '../support/session_support.dart';
import '../support/steering_support.dart';

// session-tree → Stale steer recorded as failed.
void main() {
  test('Duplicate of a stale drop after reopen', () async {
    final writer = await createWriter(await tempDir());
    final dropped = await writer.admit(
      's3',
      'fp-s3',
      details: steerDetails('x-00000001'),
      drop: () => droppedReason('stale exchange'),
    );
    expect(dropped.isNew, isTrue);
    expect(dropped.state, 'failed');
    final dir = writer.sessionDir;
    await writer.close();
    final recorded = materialize(dir).tree
        .get(SessionPath.parse('meta/requests/s3'));
    expect(recorded, containsPair('reason', 'dropped: stale exchange'));
    expect(recorded, isNot(contains('dismissed')));

    final reopened = await SessionWriter.open(dir);
    addTearDown(reopened.close);
    expect(requestOf(reopened, 's3'), recorded);
    expect(reopened.settledSteers, 0);
    final length = journalOf(dir).lengthSync();

    final again = await reopened.admit(
      's3',
      'fp-s3',
      details: steerDetails('x-00000001'),
    );

    expect(again.isNew, isFalse);
    expect(again.state, 'failed');
    expect(journalOf(dir).lengthSync(), length);
  });
}
