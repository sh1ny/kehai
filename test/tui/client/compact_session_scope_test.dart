/// terminal-client → Compact session scope.
library;

import 'dart:collection';

import 'package:kehai/src/tui/view/dock_layout.dart';
import 'package:test/test.dart';

import 'client_support.dart';
import 'prompt_rig.dart';

/// An argv of [length] words that holds none of them in memory.
final class _Words extends ListBase<String> {
  _Words(this._length);

  final int _length;

  @override
  int get length => _length;

  @override
  set length(int value) => throw UnsupportedError('fixed');

  @override
  String operator [](int index) => 'w$index';

  @override
  void operator []=(int index, String value) => throw UnsupportedError('fixed');
}

void main() {
  test('Huge prefix with a full table at the minimum size', () {
    final rig = PromptRig(columns: 60, rows: 12);
    rig.bash(
      'call-1',
      _Words(100001),
      proposed: 100000,
      command: 'run the generated script',
      full: true,
    );
    final first = rig.frame();
    if (!first.targetFits) rig.inspect();
    rig.arm();
    rig.down();
    rig.enter();
    expect(rig.answers, isEmpty);

    final frame = rig.frame();
    final row = frame.texts(RowKind.choice)[1];
    expect(row, '▸ 2 session · prefix 100000/100001 · any workspace dir: …');
    expect(row.length, lessThanOrEqualTo(60 - 2));
    expect(frame.texts(RowKind.promptTitle).single, endsWith('· table full'));
    rig.enter();
    expect(rig.answers.single, {
      'type': 'answer',
      'key': 'call-1',
      'text': 'allow-session',
      'prefix': 100000,
    });
  });

  test('Compact form too long at the minimum size', () {
    final rig = PromptRig(columns: 60, rows: 12);
    rig.bash(
      'call-1',
      _Words(100000001),
      proposed: 100000000,
      command: 'run the generated script',
    );
    final first = rig.frame();
    if (!first.targetFits) rig.inspect();
    rig.arm();
    rig.down();
    final frame = rig.frame();
    expect(
      frame.texts(RowKind.choice)[1],
      contains('session · scope too long to show; widen the terminal'),
    );
    rig.enter();
    expect(rig.answers, isEmpty);
    expect(rig.model.notice, 'scope too long to show; widen the terminal');
    expect(frameOf(rig.model).texts(RowKind.choice), [
      contains('once'),
      contains('session'),
      contains('deny'),
    ]);

    rig.up();
    rig.frame();
    rig.enter();
    expect(rig.answers.single['text'], 'allow');
  });
}
