import 'package:kehai/kehai.dart';
import 'package:test/test.dart';

import '../support/grant_support.dart';

void main() {
  late GrantHarness h;
  var advance = false;

  setUp(() async {
    advance = false;
    h = await GrantHarness.create(
      seams: ToolRuntimeSeams(
        beforeRunning: (key) async {
          // The isolated seam: the generation moves on with no rewind.
          if (advance) h.grants.revoke();
        },
      ),
    );
    for (var i = 0; i < 3; i++) {
      h.grants.revoke();
    }
    expect(h.grants.generation, 3);
  });

  test('Reservation older than a rewind', () async {
    advance = true;
    final done = h.bash('b1', 'dart test a.dart');
    final item = await h.nextPrompt();
    expect(h.answer(item, 'allow-session', prefix: 2), isNull);

    expect(await done, contains(grantRevokedReason));
    expect(h.grants.generation, 4);
    expect(h.permission('b1'), {
      'decision': 'deny',
      'by': 'session',
      'reason': grantRevokedReason,
    });
    expect(h.starts, isEmpty);
    expect(h.grants.installed, isEmpty);
    expect(h.grants.reserved, 0);
  });

  test('Covered call older than a rewind', () async {
    await h.grantCommand('b1', 'dart test a.dart');
    expect(h.permission('b1')['grant'], containsPair('id', 'g-1'));
    advance = true;

    expect(
      await h.bash('b2', 'dart test b.dart'),
      contains(grantRevokedReason),
    );
    expect(h.permission('b2'), {
      'decision': 'deny',
      'by': 'session',
      'reason': grantRevokedReason,
    });
    expect(h.starts, hasLength(1));
    expect(h.grants.installed, isEmpty);
    expect(h.grants.reserved, 0);
  });

  test('Rewind after the grant was recorded', () async {
    await h.nextTurn();
    await h.grantCommand('b1', 'dart test a.dart');
    await h.nextTurn();
    await h.writer.rewind(1);
    await pumpEventQueue();

    expect(h.grants.generation, 4);
    expect(h.grants.installed, isEmpty);
    expect(h.permission('b1')['scope'], 'session');
    final done = h.bash('b2', 'dart test b.dart');
    final item = await h.nextPrompt();
    expect(item.input['command'], 'dart test b.dart');
    h.answer(item, 'deny');
    await done;
  });
}
