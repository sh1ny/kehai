/// Selection, status and client command helpers on top of [SteerRig].
library;

import 'package:kehai/src/tui/input/events.dart';
import 'package:kehai/src/tui/view/dock_layout.dart';

import 'steer_rig.dart';

export 'package:kehai/src/tui/view/dock_layout.dart' show RowKind;

export 'steer_rig.dart';

const sol = 'gpt-6.1-sol';
const astra = 'gpt-6.3-astra';

extension SelectionRig on SteerRig {
  /// The engine's `hello`.
  void hello({
    String model = astra,
    String effort = 'medium',
    List<String> models = const [astra, sol],
    List<String> efforts = const ['low', 'medium', 'high'],
    String workspace = '/home/dev/projects/kehai',
    String session = 'S-00000001',
    int? cap,
    bool resumed = false,
  }) => event({
    'type': 'hello',
    'session': session,
    'workspace': workspace,
    'model': model,
    'effort': effort,
    'models': models,
    'efforts': efforts,
    'sensorium': {'maxTokens': ?cap},
    'resumed': resumed,
  });

  /// Picks [effort] or [model] as the pickers do.
  void pickEffort(String effort) =>
      prompt.tree.take(model.select(effort: effort));
  void pickModel(String id) => prompt.tree.take(model.select(model: id));

  /// The `select` reply accepting the selection, with [compaction] as the
  /// status at `(selection, offset)`.
  void accept({
    String? model,
    String? effort,
    int selection = 2,
    int offset = 9000,
    Map<String, Object?>? compaction,
  }) => event({
    'type': 'reply',
    'to': 'select',
    'ok': true,
    'model': ?model,
    'effort': ?effort,
    'selection': selection,
    'offset': offset,
    'turn': offset,
    'compaction': ?compaction,
  });

  /// A `compaction_status` event.
  void status(
    Map<String, Object?> compaction, {
    int selection = 1,
    int offset = 9000,
  }) => event({
    'type': 'compaction_status',
    'offset': offset,
    'turn': offset,
    'selection': selection,
    'compaction': compaction,
  });

  /// Runs client command [name] from the draft.
  void command(String name) {
    write('/$name');
    enter();
  }

  void tab() => press(const KeyEvent(Key.tab));
  void down() => press(const KeyEvent(Key.down));

  /// The status line a frame draws now; the frame is written.
  String statusDrawn() => frame().texts(RowKind.status).single;

  /// The prompts of the `submit` commands sent so far.
  List<String> get submitted => [for (final s in submits) s['text']! as String];
}

/// A compaction status with [used] tokens of a [window] capacity.
Map<String, Object?> compactionOf({
  int? used,
  int? window = 400000,
  String quality = 'estimated full request',
  String capability = 'unverified',
  String reason = 'no conclusive observation',
}) => {
  'provider': 'openai',
  'route': 'responses',
  'model': astra,
  'strategy': 'native',
  'threshold': 0.8,
  'strategySource': 'default',
  'thresholdSource': 'user config',
  'capability': capability,
  'capabilityReason': reason,
  'boundary': 'item',
  'window': window,
  'windowSource': 'catalog',
  'used': used,
  'budgetQuality': quality,
  'calibration': false,
};
