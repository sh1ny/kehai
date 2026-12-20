import 'package:kehai/src/tui/model/client_model.dart';
import 'package:test/test.dart';

import 'selection_rig.dart';

void main() {
  test('Unsupported policy', () {
    final rig = SteerRig()..hello();

    rig.status(
      compactionOf(
        used: 900,
        window: 8000,
        capability: 'unsupported',
        reason: 'capability missing',
      ),
    );

    expect(rig.statusDrawn(), contains('compaction: stopped (/context)'));
    rig.command('context');
    final lines = (rig.model.overlay! as CommandOverlay).lines;
    expect(
      lines,
      containsAll([
        'policy native at 0.8 (strategy from default, '
            'threshold from user config)',
        'capability unsupported: capability missing',
        'usage 900 / window 8000 (catalog)',
        'budget quality estimated full request',
      ]),
    );
  });
}
