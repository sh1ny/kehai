import 'package:kehai/src/tui/model/client_model.dart';
import 'package:test/test.dart';

import 'selection_rig.dart';

/// A turn running `go` on effort `medium` with [queued] queued and a pick
/// of effort `high` sent.
SteerRig _running({List<String> queued = const ['A']}) {
  final rig = SteerRig()..hello(effort: 'medium');
  rig.start('go');
  queued.forEach(rig.queue);
  rig.pickEffort('high');
  return rig;
}

void main() {
  test('Refusal after done', () {
    final rig = _running()..end();

    rig.selectRefused('unknown effort');

    expect(rig.submitted, ['go']);
    expect(rig.draft, startsWith('A'));
    expect(rig.notice, Notices.queueReturned);
  });

  test('Refusal then done in one batch', () {
    final rig = _running();

    rig.selectRefused('unknown effort');
    rig.end();

    expect(rig.model.dispatchPending, isTrue);
    expect(rig.submitted, ['go']);
    final drawn = rig.frame();
    expect(
      drawn.texts(RowKind.notice).join(),
      contains(Notices.selectionRefused),
    );
    expect(drawn.texts(RowKind.status).single, contains('medium'));
    expect(rig.submitted, ['go', 'A']);
    rig.frame();
    expect(rig.submitted, ['go', 'A']);
  });

  test('Refusal, done and Alt+M before the frame', () {
    final rig = _running();
    rig.selectRefused('unknown effort');
    rig.end();
    rig.write('B');

    rig.altM();
    expect(rig.submitted, ['go']);
    final drawn = rig.frame();

    expect(
      drawn.texts(RowKind.notice).join(),
      contains(Notices.selectionRefused),
    );
    expect(rig.submitted, ['go', 'A\n\nB']);
  });

  test('Acceptance, done and Alt+M before the frame', () {
    final rig = _running();
    rig.accept(effort: 'high');
    rig.end();
    rig.write('B');

    rig.altM();
    expect(rig.submitted, ['go']);
    expect(rig.statusDrawn(), contains('high'));

    expect(rig.submitted, ['go', 'A\n\nB']);
    rig.frame();
    expect(rig.submitted, ['go', 'A\n\nB']);
  });

  test('Last item pulled back while dispatch waits', () {
    final rig = _running()..end();
    expect(rig.model.dispatchPending, isTrue);

    rig.altUp();
    rig.accept(effort: 'high');
    rig.frame();

    expect(rig.submitted, ['go']);
    expect(rig.draft, 'A');
    rig.enter();
    expect(rig.submitted, ['go', 'A']);
  });

  test('Last item pulled back, then a refusal', () {
    final rig = _running()..end();

    rig.altUp();
    rig.selectRefused('unknown effort');
    rig.frame();

    expect(rig.submitted, ['go']);
    expect(rig.draft, 'A');
    expect(rig.notice, contains(Notices.selectionRefused));
    expect(rig.notice, isNot(Notices.queueReturned));
  });

  test('Text after a pending queued command', () {
    final rig = _running(queued: ['/review lib/a.dart'])..end();
    expect(rig.model.dispatchPending, isTrue);
    rig.write('Do not modify files.');

    rig.enter();
    expect(rig.notice, Notices.sentAlone);
    rig.altM();
    expect(rig.notice, Notices.sentAlone);

    expect(rig.draft, 'Do not modify files.');
    expect(rig.model.queue, ['/review lib/a.dart']);
    rig.accept(effort: 'high');
    rig.frame();
    expect(rig.submitted, ['go', '/review lib/a.dart']);
  });

  test('Command draft after a pending queue', () {
    final rig = _running(queued: ['fix the tests'])..end();
    rig.write('/review lib/a.dart');

    rig.enter();
    expect(rig.notice, Notices.sentAlone);
    rig.altM();
    expect(rig.notice, Notices.sentAlone);

    expect(rig.draft, '/review lib/a.dart');
    rig.accept(effort: 'high');
    rig.frame();
    expect(rig.submitted, ['go', 'fix the tests']);
  });

  test('One of two items pulled back', () {
    final rig = _running(queued: ['A', 'B'])..end();

    rig.altUp();
    rig.accept(effort: 'high');
    rig.frame();

    expect(rig.submitted, ['go', 'A']);
    expect(rig.draft, 'B');
  });

  test('Done then refusal in one batch', () {
    final rig = _running();

    rig.end();
    expect(rig.model.dispatchPending, isTrue);
    rig.selectRefused('unknown effort');

    expect(rig.model.dispatchPending, isFalse);
    expect(rig.submitted, ['go']);
    expect(rig.draft, 'A');
    expect(rig.notice, Notices.queueReturned);
  });

  test('Refusal before done', () {
    final rig = _running();

    rig.selectRefused('unknown effort');
    final drawn = rig.frame();
    expect(
      drawn.texts(RowKind.notice).join(),
      contains(Notices.selectionRefused),
    );
    expect(drawn.texts(RowKind.status).single, contains('medium'));
    expect(rig.submitted, ['go']);

    rig.end();
    expect(rig.submitted, ['go', 'A']);
  });

  test('Enter while a queue waits on a selection', () {
    final rig = _running()..end();
    rig.write('B');

    rig.enter();
    expect(rig.model.queue, ['A', 'B']);
    rig.accept(effort: 'high');
    rig.frame();

    expect(rig.submitted, ['go', 'A\n\nB']);
  });

  test('Enter after acceptance, before the frame', () {
    final rig = _running()..end();
    rig.accept(effort: 'high');
    rig.write('B');

    rig.enter();
    expect(rig.submitted, ['go']);
    rig.frame();

    expect(rig.submitted, ['go', 'A\n\nB']);
  });

  test('Refusal with an appended draft', () {
    final rig = _running()..end();
    rig.write('B');
    rig.enter();

    rig.selectRefused('unknown effort');

    expect(rig.submitted, ['go']);
    expect(rig.draft, startsWith('A\n\nB'));
  });

  test('Late interrupt with a selection outstanding', () {
    final rig = _running();

    rig.esc();
    expect(rig.sent('interrupt'), hasLength(1));
    rig.end();
    expect(rig.model.dispatchPending, isFalse);
    rig.accept(effort: 'high');
    rig.frame();

    expect(rig.submitted, ['go']);
    expect(rig.draft, 'A');
  });

  test('Enter waiting on a refused selection', () {
    final rig = SteerRig()..hello(model: astra);
    rig.pickModel(sol);
    rig.write('fix it');

    rig.enter();
    rig.selectRefused('unknown model');
    rig.frame();

    expect(rig.submits, isEmpty);
    expect(rig.draft, 'fix it');
    expect(rig.notice, contains(Notices.selectionRefused));
  });

  test('Second pick while one is outstanding', () {
    final rig = SteerRig()..hello(model: astra);
    rig.pickModel(sol);

    rig.pickModel(astra);

    expect(rig.sent('select'), hasLength(1));
    expect(rig.notice, Notices.selectionPending);
  });
}
