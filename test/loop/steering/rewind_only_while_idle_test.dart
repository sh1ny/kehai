import 'package:kehai/kehai.dart';
import 'package:test/test.dart';

import '../../support/steering_support.dart';

// turn-steering → Rewind only while idle.
void main() {
  Matcher refused() => throwsA(
    isA<SessionError>().having(
      (e) => e.reason,
      'reason',
      'cannot rewind while a turn runs',
    ),
  );

  /// A rig that ran exchanges r0 (turn 1) and r1 (turn 2), now idle.
  Future<SteerRig> twoTurns(List<List<ProviderEvent>> more) async {
    final rig = await SteerRig.create([
      textOnly('zero'),
      textOnly('one'),
      ...more,
    ]);
    addTearDown(rig.close);
    await (await rig.start('r0', 'zero')).done;
    await (await rig.start('r1', 'one')).done;
    return rig;
  }

  JournalRecord probe(SteerRig rig) => JournalRecord(
    turn: rig.writer.currentTurn,
    path: 'body/steps/s-00000001',
    op: Op.merge,
    value: {'probe': true},
  );

  test("Rewind queued ahead of a submit's admission", () async {
    final rig = await twoTurns([textOnly('two')]);
    final held = rig.holds.holdWhen((l) => l.contains('"probe"'));
    final blocker = rig.writer.apply(probe(rig));
    await held.reached;
    final rewind = expectLater(rig.writer.rewind(1), refused());
    final submit = rig.driver.submit(
      id: 'r2',
      text: 'two',
      turn: rig.writer.currentTurn,
    );
    held.release();
    await blocker;

    await rewind;
    final admitted = await submit;
    expect(admitted, isA<SubmitAdmitted>());
    expect((await (admitted as SubmitAdmitted).done).state, 'done');
    // The submit ran against the history it checked: both turns are there.
    expect(describe(rig.provider.requests.last), contains('assistant:one'));
  });

  test("Rewind queued behind a submit's admission", () async {
    final rig = await twoTurns([textOnly('two')]);
    final held = rig.holds.holdWhen((l) => l.contains('"meta/requests/r2"'));
    final started = rig.start('r2', 'two');
    await held.reached;
    final rewind = expectLater(rig.writer.rewind(1), refused());
    held.release();

    final result = await (await started).done;
    await rewind;
    expect(result.state, 'done');
    expect(rig.exchange, containsPair('request', 'r2'));
  });

  test('Rewind through a generic append', () async {
    final tool = GatedTool();
    final rig = await SteerRig.create(
      [textOnly('zero'), callStep('c1'), textOnly('done')],
      tools: {'read': tool},
    );
    addTearDown(rig.close);
    await (await rig.start('r0', 'zero')).done;
    await rig.start('r1', 'go');
    await tool.started.future;
    final lines = journalRecords(rig.writer).length;
    final generation = rig.runtime.grants.generation;

    await expectLater(
      rig.writer.apply(
        JournalRecord(
          turn: rig.writer.currentTurn,
          path: '',
          op: Op.rewind,
          value: 1,
        ),
      ),
      refused(),
    );

    expect(journalRecords(rig.writer), hasLength(lines));
    expect(rig.runtime.grants.generation, generation);
    tool.gate.complete();
    await rig.admitted.done;
  });

  test('Rewind during a turn', () async {
    final tool = GatedTool();
    final rig = await SteerRig.create(
      [textOnly('zero'), callStep('c1'), textOnly('done')],
      tools: {'read': tool},
    );
    addTearDown(rig.close);
    await (await rig.start('r0', 'zero')).done;
    await rig.start('r1', 'go');
    await tool.started.future;
    await rig.steer('s1', 'use the fake clock');
    final lines = journalRecords(rig.writer).length;

    await expectLater(rig.writer.rewind(1), refused());

    expect(journalRecords(rig.writer), hasLength(lines));
    tool.gate.complete();
    await rig.admitted.done;
    expect(rig.req('s1'), containsPair('state', 'completed'));
  });

  test('Rewind queued behind a steered step', () async {
    final tool = GatedTool();
    final rig = await SteerRig.create(
      [textOnly('zero'), callStep('c1'), textOnly('done')],
      tools: {'read': tool},
    );
    addTearDown(rig.close);
    await (await rig.start('r0', 'zero')).done;
    await rig.start('r1', 'go');
    await tool.started.future;
    await rig.steer('s1', 'use the fake clock');
    final held = rig.holds.holdWhen(
      (l) => l.contains('"body/steps/s-00000003"') && l.contains('"steers"'),
    );
    tool.gate.complete();
    await held.reached;
    final rewind = expectLater(rig.writer.rewind(1), refused());
    held.release();

    await rewind;
    await rig.admitted.done;
    expect(rig.req('s1')!['outcome'], {'step': 's-00000003'});
  });

  test('Rewind while a grant reservation is held', () async {
    final rig = await twoTurns([]);
    final reservation = rig.runtime.grants.reserve(
      (id) => PathGrant(id: id, call: 'c9', tool: 'write', path: 'a.txt'),
    )!;
    final lines = journalRecords(rig.writer).length;
    final generation = rig.runtime.grants.generation;

    final rewind = expectLater(rig.writer.rewind(1), refused());
    await rewind;

    expect(journalRecords(rig.writer), hasLength(lines));
    expect(rig.runtime.grants.generation, generation);
    reservation.release();
    await rig.writer.rewind(1);
    expect(rig.runtime.grants.generation, generation + 1);
  });
}
