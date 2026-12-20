/// terminal-client → Refusal deadlines survive fold changes.
library;

import 'package:kehai/src/tui/model/result_loader.dart';
import 'package:test/test.dart';

import 'loader_rig.dart';

const _h = 'r/000000000001';
const _tail = UnitKey.tail(_h);
const _page3 = UnitKey.page(_h, 3);
const _ms = Duration(milliseconds: 1);

List<int> _lines(int from, int to) => [for (var l = from; l <= to; l++) l];

/// A rig whose 120-line result of one-character lines has a total the
/// client learnt from its first page, at 10 s on the rig's clock (time 0
/// of the scenarios).
Rig _rig() {
  final rig = Rig()..content[_h] = List.filled(120, 'a');
  rig.view(const [ViewUnit(UnitKey.page(_h, 1))]);
  rig.drain();
  rig.view(const []);
  rig.at(_ms * 10000);
  return rig;
}

/// The reads of [rig] sent from position [since] before [before] that
/// include any of lines 117 to 120.
List<Sent> _tailReadsBefore(Rig rig, int since, Duration before) => [
  for (final r in rig.sent.skip(since))
    if (r.at < before && rig.span(r).$2 >= 117) r,
];

void main() {
  test('Fold during page backoff', () {
    final rig = _rig();
    final mark = rig.sent.length;
    rig.view(const [ViewUnit(_page3)]);
    final pageRead = rig.last(_h);
    expect(rig.span(pageRead), (81, 120));
    rig.busy(pageRead);
    rig.at(_ms * 10500);
    rig.view(const [ViewUnit(_tail)]);
    rig.at(_ms * 10999);
    expect(_tailReadsBefore(rig, mark + 1, _ms * 11000), isEmpty);
    rig.at(_ms * 11000);
    final tailReads = rig.sent.skip(mark + 1).toList();
    expect(tailReads, hasLength(1), reason: 'exactly one tail read');
    expect(tailReads.single.at, _ms * 11000);
    rig.drain();
    expect(rig.held(_tail), _lines(117, 120));
  });

  test('Unfold during tail backoff', () {
    final rig = _rig();
    final mark = rig.sent.length;
    rig.view(const [ViewUnit(_tail)]);
    final tailRead = rig.last(_h);
    rig.busy(tailRead);
    rig.at(_ms * 10500);
    rig.view(const [ViewUnit(_page3)]);
    final head = rig.last(_h);
    expect(rig.span(head), (81, 116));
    expect(head.at, _ms * 10500);
    rig.reply(head);
    expect(rig.held(_page3), _lines(81, 116));
    rig.at(_ms * 10999);
    expect(_tailReadsBefore(rig, mark + 1, _ms * 11000), isEmpty);
    rig.at(_ms * 11000);
    expect(rig.span(rig.last(_h)), (117, 120));
    rig.drain();
    expect(rig.held(_page3), _lines(81, 120));
  });
}
