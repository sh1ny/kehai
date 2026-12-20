import 'dart:io';

import 'package:kehai/kehai.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../../support/loop_support.dart';
import '../../support/session_support.dart';
import '../../support/steering_support.dart';

// turn-steering → Steer recovery on reopen.
void main() {
  test('Torn step after a committed steer admission', () async {
    final w = await createWriter(await tempDir());
    await seedExchange(w, 1, 'go', state: 'running');
    await w.admit('s7', 'fp-s7', details: steerDetails('x-00000001'));
    final dir = w.sessionDir;
    await w.close();
    final journal = journalOf(dir);
    final committed = journal.lengthSync();
    const torn =
        '{"turn":1,"path":"body/steps/s-00000002","op":"set",'
        '"value":{"exchange":"x-00000001","steers":[{"request":"s7"';
    journal.writeAsStringSync(torn, mode: FileMode.append);

    final reopened = await SessionWriter.open(dir);
    final saved = Directory(p.join(dir.path, recoveryDirName)).listSync();
    expect(saved, hasLength(1));
    expect((saved.single as File).readAsStringSync(), torn);
    // The torn bytes were cut before the settlement was appended.
    final text = journal.readAsStringSync();
    expect(text, isNot(contains('s-00000002')));
    expect(
      text.substring(committed),
      startsWith('{"turn":1,"path":"meta/requests/s7","op":"merge"'),
    );
    expect(requestOf(reopened, 's7'), containsPair('state', 'failed'));
    expect(
      requestOf(reopened, 's7'),
      containsPair('reason', 'dropped: interrupted'),
    );
    expect(
      reopened.tree.get(SessionPath.parse('body/steps/s-00000002')),
      isNull,
    );
    await reopened.close();
    final length = journal.lengthSync();

    final again = await SessionWriter.open(dir);
    addTearDown(again.close);
    expect(journal.lengthSync(), length);
    expect(again.settledSteers, 0);
  });

  /// r1 runs a held call with steer [id] admitted.
  Future<(SteerRig, GatedTool)> withSteer(String id) async {
    final tool = GatedTool();
    final rig = await SteerRig.create(
      [callStep('c1'), textOnly('after')],
      tools: {'read': tool},
    );
    addTearDown(rig.close);
    await rig.start('r1', 'go');
    await tool.started.future;
    expect(await rig.steer(id, 'use the fake clock'), isA<SteerAdmitted>());
    return (rig, tool);
  }

  /// Makes every later write of [rig] fail, as an engine that died.
  void die(SteerRig rig) => rig.holds.failWhen = (_) => true;

  test('Engine dies with a queued steer', () async {
    final (rig, tool) = await withSteer('s5');
    die(rig);
    tool.gate.complete();
    await expectLater(rig.admitted.done, throwsA(anything));

    final next = await resumeRig(rig);

    expect(next.req('s5'), containsPair('state', 'failed'));
    expect(next.req('s5'), containsPair('reason', 'dropped: interrupted'));
    expect(next.req('s5'), isNot(contains('dismissed')));
    expect(next.steeredTexts, isEmpty);
  });

  test('Engine dies after attachment', () async {
    final (rig, tool) = await withSteer('s6');
    rig.holds.failWhen = (l) =>
        l.contains('"meta/requests/s6"') && l.contains('"completed"');
    tool.gate.complete();
    await expectLater(rig.admitted.done, throwsA(anything));

    final next = await resumeRig(rig);

    expect(next.req('s6'), containsPair('state', 'completed'));
    expect(next.req('s6')!['outcome'], {'step': 's-00000002'});
    expect(next.req('r1'), containsPair('state', 'interrupted'));
    expect(next.req('r1'), containsPair('reason', 'effect-uncertain'));
  });

  test('Engine dies before the admission line is complete', () async {
    final (rig, tool) = await withSteer('s1');
    rig.holds.failWhen = (l) => admissionOf(l, 's7');
    await expectLater(rig.steer('s7', 'lost'), throwsA(isA<StorageError>()));
    tool.gate.complete();
    await expectLater(rig.admitted.done, throwsA(anything));
    final exchange = rig.admitted.exchange;

    final next = await resumeRig(rig);
    final resend = await next.steer(
      's7',
      'lost',
      exchange: exchange,
      request: 'r1',
    );

    expect(next.req('s7'), isNull);
    expect(
      resend,
      isA<SteerRefused>().having(
        (r) => r.message,
        'message',
        'idle: no exchange is running',
      ),
    );
    expect(next.req('s7'), isNull);
  });

  test(
    'Engine dies after the admission line but before its flush returned',
    () async {
      final (rig, tool) = await withSteer('s1');
      rig.holds.failFlushWhen = (l) => admissionOf(l, 's7');
      await expectLater(rig.steer('s7', 'kept'), throwsA(isA<StorageError>()));
      tool.gate.complete();
      await expectLater(rig.admitted.done, throwsA(anything));
      final exchange = rig.admitted.exchange;

      final next = await resumeRig(rig);
      final resend = await next.steer(
        's7',
        'kept',
        exchange: exchange,
        request: 'r1',
      );

      expect(next.req('s7'), containsPair('reason', 'dropped: interrupted'));
      expect(
        resend,
        isA<SteerDuplicate>().having((d) => d.state, 'state', 'failed'),
      );
    },
  );

  test('Copied step in a fork', () async {
    final dir = writeSession(
      await tempDir(),
      bytesOf([
        rec(2, '', Op.set, {
          'meta': {
            'format': 1,
            'session': 'fork',
            'lineage': {'parent': 'origin', 'parentTurn': 2},
          },
          'body': {
            'exchanges': {
              'x-00000001': {
                'request': 'r1',
                'prompt': 'go',
                'state': 'done',
                'first': 1,
                'last': 2,
              },
            },
            'steps': {
              's-00000002': {
                'exchange': 'x-00000001',
                'state': 'completed',
                'steers': [
                  {'request': 's1', 'text': 'use the fake clock'},
                ],
              },
            },
          },
        }).encode(),
      ]),
    );
    final fork = await SessionWriter.open(dir);
    await seedExchange(fork, 3, 'again', state: 'running');
    await fork.admit(
      's1',
      'fp-new',
      details: steerDetails('x-00000003', request: 'r3'),
    );
    await fork.close();

    final reopened = await SessionWriter.open(dir);
    addTearDown(reopened.close);

    expect(requestOf(reopened, 's1'), containsPair('state', 'failed'));
    expect(
      requestOf(reopened, 's1'),
      containsPair('reason', 'dropped: interrupted'),
    );
  });
}
