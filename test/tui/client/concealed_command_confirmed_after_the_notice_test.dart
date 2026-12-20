/// terminal-client → Concealed command confirmed after the notice.
library;

import 'package:kehai/src/tui/model/client_model.dart';
import 'package:test/test.dart';

import 'steer_rig.dart';

void main() {
  test('Enters acquired before the notice', () {
    final rig = SteerRig();
    rig.paste(twelveLines('/quit now'));
    rig.at(100);

    // Both Enters were acquired at 100 ms, before any frame drew the notice.
    final first = rig.enter(ms: 100);
    expect(first, isNot(contains(isA<ExitClient>())));
    expect(rig.notice, Notices.pasteStarts('quit'));
    rig.at(200);
    rig.frame();
    final second = rig.enter(ms: 100);

    expect(second, isNot(contains(isA<ExitClient>())));
    expect(rig.notice, Notices.pasteStarts('quit'));
    expect(rig.model.draft.hasChip, isTrue);

    rig.at(300);
    expect(rig.enter(), contains(isA<ExitClient>()));
  });
}
