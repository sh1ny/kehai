import 'dart:async';

import 'package:kehai/kehai.dart';
import 'package:test/test.dart';

import '../support/grant_support.dart';

/// Holds the real gate's outcome until [release] completes.
final class _Slow implements CallStage {
  _Slow(this.inner);

  final CallStage inner;
  final Completer<void> decided = Completer<void>();
  final Completer<void> release = Completer<void>();

  @override
  Future<StageOutcome> check(StageCall call, CancelToken cancel) async {
    final outcome = await inner.check(call, cancel);
    decided.complete();
    await release.future;
    return outcome;
  }
}

void main() {
  test('Cancelled while the gate decides', () async {
    late _Slow slow;
    final h = await GrantHarness.create(gate: (real) => slow = _Slow(real));

    final done = h.bash('b1', 'dart test a.dart');
    final item = await h.nextPrompt();
    expect(h.answer(item, 'allow-session', prefix: 2), isNull);
    await slow.decided.future;
    expect(h.grants.reserved, 1);
    await h.runtime.cancelTurn();
    await done;
    slow.release.complete();
    await pumpEventQueue();

    expect(h.grants.reserved, 0);
    expect(h.grants.installed, isEmpty);
    final permission = h.node('b1')['permission'] as Map<String, Object?>?;
    expect(permission?['scope'], isNot('session'));
    expect(h.starts, isEmpty);
  });

  test('Cancelled before the running record', () async {
    late GrantHarness h;
    h = await GrantHarness.create(
      seams: ToolRuntimeSeams(
        beforeRunning: (key) async => unawaited(h.runtime.cancelTurn()),
      ),
    );

    final done = h.bash('b1', 'dart test a.dart');
    final item = await h.nextPrompt();
    expect(h.answer(item, 'allow-session', prefix: 2), isNull);
    await done;

    expect(h.node('b1')['status'], 'cancelled');
    expect(h.permission('b1'), {
      'decision': 'allow',
      'by': 'answer',
      'scope': 'none',
      'reason': grantCancelledReason,
    });
    expect(h.grants.installed, isEmpty);
    expect(h.grants.reserved, 0);
    expect(h.starts, isEmpty);
  });
}
