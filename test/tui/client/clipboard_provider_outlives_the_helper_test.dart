// The client owns the launched helper until its exit and starts the next
// one only after it; the provider the helper leaves behind is not its own.
import 'package:kehai/src/tui/clipboard/clipboard_routes.dart';
import 'package:kehai/src/tui/clipboard/copier.dart';
import 'package:test/test.dart';

import 'clipboard_rig.dart';

void main() {
  test('Next helper waits for the launched process', () async {
    final starter = FakeStarter();
    final rig = CopyRig((_) => starter.route);
    rig.copyNow('first');
    await settle();
    final first = starter.helpers.single;
    // It read its input and left a background provider running; the
    // provider is outside the launched process the client holds.
    expect(first.text, 'first');
    rig.at(100);
    rig.copyNow('second');
    await settle();
    expect(starter.helpers, hasLength(1), reason: 'the first has not exited');

    rig.at(300);
    first.exit(0);
    await settle();
    rig.build();
    await settle();
    expect(starter.helpers, hasLength(2));
    expect(starter.helpers.last.text, 'second');
    expect(first.kills, 0, reason: 'nothing killed');
    expect(rig.notices.first, 'copied 5 characters');
  });

  test('Copy after a helper killed past the handoff', () async {
    final starter = FakeStarter();
    starter.configure = (h) {
      if (starter.helpers.isEmpty) h.acceptClose = false;
    };
    final rig = CopyRig((_) => starter.route);
    rig.copyNow('first');
    await settle();
    final first = starter.helpers.single;
    expect(first.text, 'first', reason: 'the input was handed over');
    rig.at(2000);
    expect(first.kills, 1);
    await settle();
    expect(first.exited, isTrue);
    expect(rig.notices, [CopyNotices.timedOut]);

    rig.copyNow('second');
    await settle();
    expect(starter.helpers, hasLength(2));
    expect(starter.helpers.last.text, 'second');
  });

  test('Helper route not qualified', () async {
    final starter = FakeStarter();
    final rig = CopyRig(
      (_) => HelperClipboard('xclip', starter.start, qualified: false),
    );
    rig.copyNow('some text');
    await settle();
    expect(starter.helpers, isEmpty);
    expect(starter.gates, isEmpty);
    expect(rig.notices, [
      "copy unavailable: hold Shift while selecting to use the terminal's "
          'own selection',
    ]);
  });
}
