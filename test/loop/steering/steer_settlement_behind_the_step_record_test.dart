import 'dart:io';

import 'package:kehai/kehai.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../../support/session_support.dart';
import '../../support/steering_support.dart';

// turn-steering → Steer settlement behind the step record.
void main() {
  bool stepRecord(String line, String step) =>
      line.contains('"body/steps/$step"') && line.contains('"steers"');

  test('Interrupt while the attachment waits', () async {
    final tool = GatedTool();
    final rig = await SteerRig.create(
      [callStep('c1'), textOnly('unused'), textOnly('next')],
      tools: {'read': tool},
    );
    addTearDown(rig.close);
    await rig.start('r1', 'go');
    await tool.started.future;
    await rig.steer('s1', 'use the fake clock');
    late GateHolders holders;
    rig.onCaptured = () async {
      rig.onCaptured = null;
      holders = GateHolders(rig.runtime.writeGate);
    };
    rig.onAttachQueued = (_) {
      rig.driver.interrupt().ignore();
      holders.releaseAll();
    };
    tool.gate.complete();

    final result = await rig.admitted.done;

    expect(result.state, 'cancelled');
    expect(rig.steps, hasLength(1));
    expect(rig.req('s1'), containsPair('state', 'failed'));
    expect(rig.req('s1'), containsPair('reason', 'dropped: cancelled'));
    await (await rig.start('r2', 'next')).done;
    expect(
      describe(rig.provider.requests.last),
      isNot(contains('user:use the fake clock')),
    );
  });

  test('Interrupt during the held flush', () async {
    final tool = GatedTool();
    final rig = await SteerRig.create(
      [callStep('c1'), textOnly('unused'), textOnly('next')],
      tools: {'read': tool},
    );
    addTearDown(rig.close);
    final held = rig.holds.holdWhen((l) => stepRecord(l, 's-00000002'));
    await rig.start('r1', 'go');
    await tool.started.future;
    await rig.steer('s1', 'use the fake clock');
    tool.gate.complete();
    await held.reached;
    final interrupted = rig.driver.interrupt();
    held.release();
    await interrupted;

    expect((await rig.admitted.done).state, 'cancelled');
    expect(rig.stepAt(2)!['state'], 'cancelled');
    expect(rig.req('s1'), containsPair('state', 'completed'));
    expect(rig.req('s1')!['outcome'], {'step': 's-00000002'});
    await (await rig.start('r2', 'next')).done;
    final items = describe(rig.provider.requests.last);
    expect(items, contains('user:use the fake clock'));
  });

  test('Interrupt during a calibration attachment', () async {
    final tool = GatedTool();
    final rig = await SteerRig.create(
      [
        [
          CompactionItem(compactionItem('A'), outputIndex: 0),
          readAt('c1', 1),
          toolUse,
        ],
        textOnly('unused'),
        textOnly('never sent'),
      ],
      tools: {'read': tool},
      config: nativeSettings(),
      providerId: 'openai',
      model: 'gpt-5.5',
      estimate: 5000,
    );
    addTearDown(rig.close);
    final held = rig.holds.holdWhen((l) => stepRecord(l, 's-00000002'));
    await rig.start('r1', 'go');
    await tool.started.future;
    await rig.steer('s1', 'use the fake clock');
    tool.gate.complete();
    await held.reached;
    final interrupted = rig.driver.interrupt();
    held.release();
    await interrupted;
    await rig.admitted.done;

    expect(rig.stepAt(2)!['calibration'], isTrue);
    expect(rig.req('s1')!['outcome'], {'step': 's-00000002'});
    final next = await (await rig.start('r2', 'next')).done;
    expect(next.state, 'stopped');
    expect(next.reason, contains('calibration allowance consumed'));
    // Step 2 was cancelled before its request; r2 sent nothing.
    expect(rig.provider.requests, hasLength(1));
    expect(rig.req('s1'), containsPair('state', 'completed'));
  });

  test('Write gate saturated', () async {
    final tool = GatedTool();
    final rig = await SteerRig.create(
      [callStep('c1'), textOnly('done')],
      tools: {'read': tool},
    );
    addTearDown(rig.close);
    await rig.start('r1', 'go');
    await tool.started.future;
    for (var i = 1; i <= 16; i++) {
      expect(await rig.steer('s$i', 'steer $i'), isA<SteerAdmitted>());
    }
    late GateHolders holders;
    rig.onCaptured = () async {
      rig.onCaptured = null;
      holders = GateHolders(rig.runtime.writeGate);
    };
    final others = <Future<void>>[];
    rig.onAttachQueued = (_) {
      for (final n in [1, 2]) {
        others.add(
          rig.runtime.writeGate.run(
            () => rig.writer.apply(
              JournalRecord(
                turn: rig.writer.currentTurn,
                path: 'body/steps/s-00000001',
                op: Op.merge,
                value: {'probe': n},
              ),
            ),
          ),
        );
      }
      holders.releaseOne();
    };
    tool.gate.complete();
    await rig.admitted.done;
    holders.releaseAll();
    await Future.wait(others);

    final paths = [
      for (final r in journalRecords(rig.writer)) r['path'] as String,
    ];
    final at = paths.indexOf('body/steps/s-00000002');
    expect(at, isNonNegative);
    expect(paths.sublist(at + 1, at + 17), [
      for (var i = 1; i <= 16; i++) 'meta/requests/s$i',
    ]);
  });

  test('Failure after the step record', () async {
    final tool = GatedTool();
    final rig = await SteerRig.create(
      [callStep('c1'), textOnly('done')],
      tools: {'read': tool},
    );
    addTearDown(rig.close);
    await rig.start('r1', 'go');
    await tool.started.future;
    await rig.steer('s1', 'one');
    await rig.steer('s2', 'two');
    rig.holds.failWhen = (l) =>
        l.contains('"meta/requests/s2"') && l.contains('"completed"');
    tool.gate.complete();

    await expectLater(rig.admitted.done, throwsA(anything));

    final session = rig.writer.sessionDir;
    await expectLater(rig.close(), completes);
    final reopened = await SessionWriter.open(session);
    addTearDown(reopened.close);
    final s2 =
        reopened.tree.get(SessionPath.parse('meta/requests/s2'))!
            as Map<String, Object?>;
    expect(s2['state'], 'completed');
    expect(s2['outcome'], {'step': 's-00000002'});
  });

  test('Reopen after each record', () async {
    final tool = GatedTool();
    final rig = await SteerRig.create(
      [callStep('c1'), textOnly('done')],
      tools: {'read': tool},
    );
    addTearDown(rig.close);
    await rig.start('r1', 'go');
    await tool.started.future;
    await rig.steer('s1', 'one');
    await rig.steer('s2', 'two');
    tool.gate.complete();
    await rig.admitted.done;
    final session = rig.writer.sessionDir;
    await rig.close();
    final lines = File(journalOf(session).path)
        .readAsLinesSync()
        .where((l) => l.trim().isNotEmpty)
        .toList();
    final step = lines.indexWhere((l) => stepRecord(l, 's-00000002'));
    expect(lines[step + 1], contains('"meta/requests/s1"'));
    expect(lines[step + 2], contains('"meta/requests/s2"'));

    for (final keep in [step + 1, step + 2, step + 3]) {
      final copy = Directory(p.join((await tempDir()).path, 's'));
      copyTree(session, copy);
      File(journalOf(copy).path)
          .writeAsStringSync('${lines.sublist(0, keep).join('\n')}\n');
      final reopened = await SessionWriter.open(copy);
      for (final id in ['s1', 's2']) {
        final node =
            reopened.tree.get(SessionPath.parse('meta/requests/$id'))!
                as Map<String, Object?>;
        expect(node['state'], 'completed', reason: 'cut at $keep, $id');
        expect(node['outcome'], {'step': 's-00000002'});
      }
      await reopened.close();
    }
  });
}
