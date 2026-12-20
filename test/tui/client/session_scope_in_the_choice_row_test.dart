/// terminal-client → Session scope in the choice row.
library;

import 'package:kehai/src/tui/view/dock_layout.dart';
import 'package:test/test.dart';

import 'client_support.dart';
import 'prompt_rig.dart';

const _path = 'lib/src/client/render/transcript_view.dart';

/// Inspects when the target did not fit, then waits out the arming delay.
void _seen(PromptRig rig) {
  if (!rig.frame().targetFits) rig.inspect();
  rig.arm();
}

void main() {
  test('Directory scope disclosed', () {
    final rig = PromptRig();
    rig.bash('call-1', ['dart', 'test', 'a.dart'], directory: 'packages/a');
    _seen(rig);
    rig.down();
    rig.enter();
    expect(rig.answers, isEmpty);

    final frame = rig.frame();
    expect(
      sessionRow(frame.texts(RowKind.choice)),
      contains('session · prefix 2 of 3 words · any workspace dir: dart test'),
    );
    expect(frame.texts(RowKind.target), contains('in packages/a'));
    rig.enter();
    expect(rig.answers.single['text'], 'allow-session');

    // Lengthening to the exact grant keeps both on screen.
    final exact = PromptRig();
    exact.bash('call-2', ['dart', 'test', 'a.dart'], directory: 'packages/a');
    _seen(exact);
    exact.down();
    exact.right();
    final drawn = frameOf(exact.model);
    expect(
      sessionRow(drawn.texts(RowKind.choice)),
      contains('session · exact 3 words · any workspace dir'),
    );
    expect(drawn.texts(RowKind.target), contains('in packages/a'));
  });

  test('Exact grant at the minimum size', () {
    final rig = PromptRig(columns: 60, rows: 12);
    rig.bash('call-1', ['dart', 'test', 'a.dart']);
    _seen(rig);
    rig.down();
    rig.right();
    rig.enter();
    expect(rig.answers, isEmpty);

    final row = rig.frame().texts(RowKind.choice)[1];
    expect(
      row,
      startsWith('▸ 2 session · exact 3 words · any workspace dir: '),
    );
    expect(
      'session · exact 3 words · any workspace dir: dart test a.dart',
      startsWith(row.substring(4).replaceAll('…', '')),
    );
    rig.enter();
    expect(rig.answers.single, {
      'type': 'answer',
      'key': 'call-1',
      'text': 'allow-session',
      'prefix': 3,
    });
  });

  test('File grant at the minimum size', () {
    final rig = PromptRig(columns: 60, rows: 12);
    rig.permission(
      'call-1',
      'write',
      {'path': _path, 'content': 'x'},
      choices: const ['allow', 'allow-session', 'deny'],
      grant: {'kind': 'path', 'tool': 'write', 'path': _path},
    );
    rig.inspect();
    rig.frame();
    rig.right();
    rig.enter();
    expect(rig.answers, isEmpty);

    final frame = rig.frame();
    expect(
      frame.texts(RowKind.choice)[1],
      '▸ 2 session · write lib/src/…/transcript_view.dart',
    );
    rig.enter();
    expect(rig.answers.single, {
      'type': 'answer',
      'key': 'call-1',
      'text': 'allow-session',
    });
  });

  test('Prefix changed after inspection at the minimum size', () {
    final rig = PromptRig(columns: 60, rows: 12);
    rig.bash('call-1', ['dart', 'test', '-j', '1', '--name', 'slot']);
    rig.frame();
    rig.inspect();
    rig.down();
    rig.right();
    rig.enter();
    expect(rig.answers, isEmpty);

    expect(
      rig.frame().texts(RowKind.choice)[1],
      contains('prefix 3 of 6 words · any workspace dir: '),
    );
    rig.enter();
    expect(rig.answers.single['prefix'], 3);
  });
}
