/// terminal-client → Grant program shown.
library;

import 'package:kehai/src/tui/view/dock_layout.dart';
import 'package:test/test.dart';

import 'client_support.dart';
import 'prompt_rig.dart';

/// The dock rows from the target to the first choice.
List<String> _beforeChoices(PromptRig rig) {
  final rows = frameOf(rig.model).rows;
  final first = rows.indexWhere((r) => r.kind == RowKind.choice);
  return [
    for (final row in rows.take(first))
      if (row.kind == RowKind.target) row.text,
  ];
}

void main() {
  test('Two installations of one program', () {
    final rig = PromptRig();
    rig.bash(
      'call-1',
      ['dart', 'test', 'a.dart'],
      program: '/opt/sdk-b/bin/dart',
      directory: '/srv/src/kehai',
      extra: {'cwd': '/srv/src/kehai'},
    );
    expect(_beforeChoices(rig), [
      'dart test a.dart',
      'program /opt/sdk-b/bin/dart',
      'in /srv/src/kehai',
    ]);
  });

  test('Call without a working directory', () {
    final rig = PromptRig();
    rig.bash('call-1', ['dart', 'test'], directory: '/srv/src/kehai');
    expect(_beforeChoices(rig), contains('in /srv/src/kehai'));
    rig.ctrlO();
    expect(
      frameOf(rig.model).texts(RowKind.detail),
      containsAll(['program /usr/bin/dart', 'in /srv/src/kehai']),
    );
  });
}
