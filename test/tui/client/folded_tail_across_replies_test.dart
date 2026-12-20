/// terminal-client → Folded tail across replies.
library;

import 'package:kehai/src/tui/model/result_loader.dart';
import 'package:test/test.dart';

import 'loader_rig.dart';

const _h = 'r/000000000001';
const _x = 'r/0000000000e1';
const _tail = UnitKey.tail(_h);

/// A 120-line result ending in [last] four lines.
List<String> _result(List<String> last) => [
  for (var i = 1; i <= 116; i++) 'line $i',
  ...last,
];

void main() {
  test('Four large lines', () {
    final rig = Rig()..content[_h] = _result(List.filled(4, ascii(50 * kib)));
    rig.view(const [ViewUnit(_tail)]);
    rig.drain();
    expect(
      [for (final r in rig.sent) (r.from, r.lines)],
      [(-4, 4), (118, 3), (119, 2), (120, 1)],
    );
    expect(rig.held(_tail), [117, 118, 119, 120]);
    final shown = rig.loader.shown(_tail)!;
    expect(shown.start! - 1, 116, reason: 'the hint counts 116 lines');
    expect(shown.lines.values.where((l) => l.cut), isEmpty);
    rig.expectNoRangeReadTwice(_h);
  });

  test('Oversized first tail line', () {
    final rig = Rig()
      ..content[_h] = _result([ascii(200 * kib), 'done', 'done', 'done']);
    rig.view(const [ViewUnit(_tail)]);
    rig.drain();
    expect(rig.sent, hasLength(2));
    expect(rig.span(rig.sent[1]), (118, 120));
    final shown = rig.loader.shown(_tail)!;
    expect(shown.lines.keys, [117, 118, 119, 120]);
    expect(shown.lines[117]!.cut, isTrue);
    expect(shown.lines[117]!.text.length, lessThan(64 * kib));
    expect(
      [for (final l in shown.lines.values.skip(1)) l.text],
      ['done', 'done', 'done'],
    );
    expect(shown.start! - 1, 116);
  });

  test('Recovery after a partly committed tail', () {
    final rig = Rig()
      ..content[_h] = _result(List.filled(4, ascii(50 * kib)))
      ..content[_x] = ['x'];
    rig.view(const [ViewUnit(_tail)]);
    rig.reply(rig.last(_h));
    expect(rig.held(_tail), [117], reason: '117 committed at the head');
    final from118 = rig.last(_h);
    // X scrolls in above: its read holds a credit and stays unanswered.
    rig.view(const [ViewUnit(UnitKey.tail(_x)), ViewUnit(_tail)]);
    final readX = rig.last(_x);
    rig.reply(from118);
    expect(rig.loader.staged, 1, reason: '118 staged behind X');
    final from119 = rig.last(_h);
    expect(rig.span(from119), (119, 120));
    // Another scroll drops staged 118; 117 stays committed.
    rig.view(const [ViewUnit(_tail)]);
    expect(rig.loader.staged, 0);
    expect(rig.held(_tail), [117]);
    final recovery = rig.last(_h);
    expect((recovery.from, recovery.lines), (118, 1));
    rig.reply(recovery);
    rig.drain();
    expect(rig.outstanding, isEmpty);
    expect(readX, isNotNull);
    expect(rig.held(_tail), [117, 118, 119, 120]);
    final shown = rig.loader.shown(_tail)!;
    expect(shown.lines.values.where((l) => l.cut), isEmpty);
    expect(rig.returned[_h]!.where((l) => l == 117), hasLength(1));
    expect(rig.returned[_h]!.where((l) => l == 119), hasLength(1));
    expect(rig.loader.inFlight + rig.loader.staged, 0);
  });
}
