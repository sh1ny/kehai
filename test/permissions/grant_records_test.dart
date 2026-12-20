import 'package:kehai/kehai.dart';
import 'package:test/test.dart';

import '../support/grant_support.dart';

void main() {
  test('Grant not yet committed', () async {
    final h = await GrantHarness.create();
    final granting = h.gate.check(
      h.stageBash('b1', 'dart test a.dart'),
      CancelToken(),
    );
    final first = await h.nextPrompt();
    expect(h.answer(first, 'allow-session', prefix: 2), isNull);
    final outcome = await granting;
    expect(outcome.record, {
      'decision': 'allow',
      'by': 'answer',
      'scope': 'session',
      'grant': {
        'id': 'g-1',
        'kind': 'prefix',
        'match': 'prefix',
        'prefix': ['dart', 'test'],
        'program': h.program('dart'),
        'root': h.workspace.path,
      },
      'target': h.workspace.path,
    });
    // The reservation is held, not installed: the record has not committed.
    expect(h.grants.installed, isEmpty);

    final covered = h.gate.check(
      h.stageBash('b2', 'dart test b.dart'),
      CancelToken(),
    );
    final second = await h.nextPrompt();
    expect(second.key, callKey('b2'));
    h.answer(second, 'deny');
    expect((await covered).denyReason, 'denied by the user');
    outcome.grant!.reservation!.release();
  });
}
