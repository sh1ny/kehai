/// terminal-client → Long command names in a paste.
library;

import 'package:kehai/src/tui/model/client_model.dart';
import 'package:test/test.dart';

import 'steer_rig.dart';

/// Pastes a command named [name], presses Enter, draws a frame and presses
/// Enter again; both presses must be refused.
SteerRig _refusedTwice(String name, {int columns = 80, int rows = 24}) {
  final rig = SteerRig(columns: columns, rows: rows);
  final paste = twelveLines('/$name');
  rig.paste(paste);
  for (var press = 0; press < 2; press++) {
    expect(rig.enter(), isNot(contains(isA<ExitClient>())));
    expect(rig.notice, Notices.longCommand);
    rig.frame();
  }
  expect(rig.submits, isEmpty);
  expect(rig.draft, paste);
  expect(rig.model.queue, isEmpty);
  return rig;
}

void main() {
  test('Long command name in a paste', () {
    final rig = _refusedTwice('a' * 2100, columns: 60, rows: 12);

    expect(
      rig.model.draft.chips.single.label,
      contains('starts with a long command'),
    );
  });

  test('Double-width command name', () {
    _refusedTwice('\u6f22' * 24);
  });

  test('Command name with control markers', () {
    _refusedTwice('q${'\u0001' * 20}');
  });
}
