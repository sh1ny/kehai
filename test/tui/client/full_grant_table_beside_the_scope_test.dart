/// terminal-client → Full grant table beside the scope.
library;

import 'package:kehai/src/tui/view/dock_layout.dart';
import 'package:test/test.dart';

import 'client_support.dart';
import 'prompt_rig.dart';

/// The session row and title of a prompt opened by [open] at 60×12, with
/// `session` selected.
(String, String) _drawn(void Function(PromptRig rig) open) {
  final rig = PromptRig(columns: 60, rows: 12);
  open(rig);
  rig.down();
  final frame = frameOf(rig.model);
  return (
    frame.texts(RowKind.choice)[1],
    frame.texts(RowKind.promptTitle).single,
  );
}

void main() {
  test('Command prefix with a full table at the minimum size', () {
    final argv = ['dart', 'test', 'test/a_test.dart'];
    final (free, freeTitle) = _drawn((rig) => rig.bash('call-1', argv));
    final (full, fullTitle) = _drawn(
      (rig) => rig.bash('call-1', argv, full: true),
    );
    expect(free, contains('prefix 2 of 3 words · any workspace dir'));
    expect(full, free);
    expect(freeTitle, isNot(endsWith('· table full')));
    expect(fullTitle, endsWith('· table full'));
  });

  test('File grant with a full table at the minimum size', () {
    const path = 'lib/src/client/render/transcript_view.dart';
    final (row, title) = _drawn(
      (rig) => rig.permission(
        'call-1',
        'write',
        {'path': path, 'content': 'x'},
        choices: const ['allow', 'allow-session', 'deny'],
        grant: {'kind': 'path', 'tool': 'write', 'path': path, 'table': 'full'},
      ),
    );
    expect(row, '▸ 2 session · write lib/src/…/transcript_view.dart');
    expect(title, endsWith('· table full'));
  });
}
