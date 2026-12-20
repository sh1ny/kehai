import 'package:kehai/src/tui/model/client_model.dart';
import 'package:test/test.dart';

import 'selection_rig.dart';

/// A turn running `go` with [queued] queued and a pick of effort `high`.
SteerRig _running({List<String> queued = const []}) {
  final rig = SteerRig()..hello(effort: 'medium');
  rig.start('go');
  queued.forEach(rig.queue);
  rig.pickEffort('high');
  return rig;
}

void main() {
  test('Second pick before the frame', () {
    final rig = _running(queued: ['A'])..end();
    expect(rig.model.dispatchPending, isTrue);
    rig.accept(effort: 'high');

    rig.pickEffort('low');

    expect(rig.notice, Notices.selectionPending);
    expect(rig.sent('select'), hasLength(1));
    expect(rig.statusDrawn(), contains('high'));
    expect(rig.submitted, ['go', 'A']);
    rig.pickEffort('low');
    expect(rig.sent('select'), hasLength(2));
  });

  test('Second pick before a refusal is drawn', () {
    final rig = _running(queued: ['A'])..end();
    rig.selectRefused('unknown effort');

    rig.pickEffort('low');

    expect(rig.notice, Notices.selectionPending);
    expect(rig.sent('select'), hasLength(1));
    expect(rig.draft, 'A');
    rig.frame();
    rig.pickEffort('low');
    expect(rig.sent('select'), hasLength(2));
  });

  test('Done with an empty queue during a selection', () {
    final rig = _running()..end();
    expect(rig.model.dispatchPending, isFalse);
    rig.write('A');

    rig.altM();
    rig.char('B');
    rig.accept(effort: 'high');
    rig.frame();

    expect(rig.submitted, ['go']);
    expect(rig.steers, isEmpty);
    expect(rig.draft, 'AB');
  });

  test('Done with an empty queue, then acceptance', () {
    final rig = _running()..end();
    rig.write('A');

    rig.altM();
    rig.accept(effort: 'high');
    rig.frame();

    expect(rig.submitted, ['go', 'A']);
    expect(rig.draft, isEmpty);
  });

  test('Done with an empty queue, then refusal', () {
    final rig = _running()..end();
    rig.write('A');

    rig.altM();
    rig.selectRefused('unknown effort');
    rig.frame();

    expect(rig.submitted, ['go']);
    expect(rig.draft, 'A');
    expect(rig.notice, contains(Notices.selectionRefused));
  });

  test('Alt+M while a queue waits on a selection', () {
    final rig = _running(queued: ['A'])..end();
    rig.write('B');

    rig.altM();
    expect(rig.submitted, ['go']);
    rig.accept(effort: 'high');
    rig.frame();

    expect(rig.submitted, ['go', 'A\n\nB']);
  });

  test('Alt+M while a queue waits, then a refusal', () {
    final rig = _running(queued: ['A'])..end();
    rig.write('B');

    rig.altM();
    rig.selectRefused('unknown effort');
    rig.frame();

    expect(rig.submitted, ['go']);
    expect(rig.draft, startsWith('A\n\nB'));
  });

  test('Alt+M while a queue waits, payload too large', () {
    final a = bytesOf(700 * kib, 'a');
    final b = bytesOf(400 * kib, 'b');
    final rig = _running(queued: [a])..end();
    rig.write(b);

    rig.altM();
    rig.accept(effort: 'high');
    rig.frame();

    expect(rig.submitted, ['go']);
    expect(rig.draft, startsWith('$a\n\n$b'));
    expect(rig.notice, Notices.tooLargeToSend);
  });
}
