// Card reads around the view: reads only for cards within one window of
// it, visible cards first.
import 'package:kehai/src/tui/model/result_loader.dart';
import 'package:test/test.dart';

import 'tree_rig.dart';

void main() {
  test('Large resumed session', () {
    final rig = TreeRig(columns: 100, rows: 40);
    final names = [for (var i = 1; i <= 2000; i++) 'h$i'];
    rig.snapshot(
      treeOf(
        exchangeState: 'completed',
        steps: {
          stepKey(2): step(output: [for (final h in names) callEntry('c-$h')]),
        },
        calls: {
          for (final h in names)
            'c-$h': call(input: {'command': h}, summary: '$h done', handle: h),
        },
      ),
      turn: 3,
    );

    // The reads are held: nothing answers them.
    final window = rig.model.transcript.lastWindow!;
    final visible = {for (final unit in window.visible) unit.key.handle};
    expect(visible.length, greaterThanOrEqualTo(4));
    final inReach = {...visible, for (final unit in window.nearby) unit.handle};
    // One window above and below holds a few cards, not thousands.
    expect(inReach.length, lessThan(30));
    expect(
      rig.model.loader.view.nearby.map((u) => u.handle),
      everyElement(isIn(inReach)),
    );
    expect(rig.model.loader.inFlight, readCredits);
    expect(rig.open.map((r) => r['handle']), everyElement(isIn(visible)));
    expect(rig.reads, hasLength(readCredits));

    // Scrolling far away drops the queued reads that left the range: once
    // the held reads return, only cards near the new view are read.
    rig.scroll(800);
    final moved = rig.model.transcript.lastWindow!;
    final nowInReach = {
      for (final unit in moved.visible) unit.key.handle,
      for (final unit in moved.nearby) unit.handle,
    };
    expect(nowInReach.intersection(inReach), isEmpty);
    expect(
      rig.model.loader.view.nearby.map((u) => u.handle),
      everyElement(isIn(nowInReach)),
    );
    final held = rig.open;
    for (final read in held) {
      rig.reply(read, [for (var i = 1; i <= 10; i++) 'line $i']);
    }
    final after = rig.reads.skip(held.length).toList();
    expect(after, isNotEmpty);
    expect(after.map((r) => r['handle']), everyElement(isIn(nowInReach)));
    expect(rig.open.length, lessThanOrEqualTo(readCredits));
  });
}
