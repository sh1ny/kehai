/// terminal-client → Prompt detail and free-text answers.
library;

import 'package:kehai/src/tui/model/client_model.dart';
import 'package:kehai/src/tui/view/dock_layout.dart';
import 'package:test/test.dart';

import 'prompt_rig.dart';

void main() {
  test('Long input', () {
    final rig = PromptRig(columns: 80, rows: 30);
    final lines = [for (var i = 1; i <= 300; i++) 'line $i of the file'];
    rig.permission('call-1', 'write', {
      'path': 'notes.txt',
      'content': lines.join('\n'),
    });
    rig.arm();
    rig.ctrlO();
    expect(rig.model.overlay, isA<DetailOverlay>());

    final seen = <String>{};
    var frame = rig.frame();
    for (var i = 0; i < 100; i++) {
      seen.addAll(frame.texts(RowKind.detail));
      if (frame.detail && seen.contains('line 300 of the file')) break;
      rig.pageDown();
      frame = rig.frame();
    }
    for (final line in lines) {
      expect(seen.any((row) => row.contains(line)), isTrue, reason: line);
    }

    rig.esc();
    expect(rig.model.overlay, isNull);
    expect(rig.model.prompts.active?.key, 'call-1');
    expect(rig.answers, isEmpty);
  });
}
