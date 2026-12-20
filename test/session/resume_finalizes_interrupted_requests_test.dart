import 'dart:io';

import 'package:kehai/kehai.dart';
import 'package:test/test.dart';

import '../support/loop_support.dart';
import '../support/session_support.dart';
import '../support/steering_support.dart';

// session-tree → Resume finalizes interrupted requests.
void main() {
  late Directory root;
  setUp(() async => root = await tempDir());

  test('Admitted request becomes interrupted', () async {
    final writer = await createWriter(root);
    await writer.admit('q7', 'fp-7');
    final dir = writer.sessionDir;
    await writer.close();

    final reopened = await SessionWriter.open(dir);
    addTearDown(reopened.close);

    expect(reopened.interruptedRequests, 1);
    expect(reopened.settledSteers, 0);
    expect(requestOf(reopened, 'q7'), containsPair('state', 'interrupted'));
    expect(
      requestOf(reopened, 'q7'),
      containsPair('reason', 'effect-uncertain'),
    );
    final duplicate = await reopened.admit('q7', 'fp-7');
    expect(duplicate.isNew, isFalse);
    expect(duplicate.state, 'interrupted');
  });

  test('Delivered steer settled', () async {
    final writer = await createWriter(root);
    await seedExchange(writer, 1, 'go', state: 'running');
    await writer.admit('s1', 'fp-s1', details: steerDetails('x-00000001'));
    await seedStep(writer, 2, exchange: 1);
    await listSteers(writer, 2, [('s1', 'use the fake clock')]);
    final dir = writer.sessionDir;
    await writer.close();

    final reopened = await SessionWriter.open(dir);
    addTearDown(reopened.close);

    expect(requestOf(reopened, 's1'), containsPair('state', 'completed'));
    expect(requestOf(reopened, 's1')!['outcome'], {'step': 's-00000002'});
    expect(reopened.interruptedRequests, 0);
    expect(reopened.settledSteers, 1);
  });

  test('Undelivered steer dropped', () async {
    final writer = await createWriter(root);
    await seedExchange(writer, 1, 'go', state: 'running');
    await seedStep(writer, 1, exchange: 1);
    await writer.admit('s2', 'fp-s2', details: steerDetails('x-00000001'));
    final dir = writer.sessionDir;
    await writer.close();

    final reopened = await SessionWriter.open(dir);
    addTearDown(reopened.close);

    final s2 = requestOf(reopened, 's2')!;
    expect(s2['state'], 'failed');
    expect(s2['reason'], 'dropped: interrupted');
    expect(s2, isNot(contains('dismissed')));
    expect(reopened.interruptedRequests, 0);
  });

  test('Fork reuses a steer id', () async {
    final dir = writeSession(
      root,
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
    final admitted = await fork.admit(
      's1',
      'fp-new',
      details: steerDetails('x-00000003', request: 'r3'),
    );
    expect(admitted.isNew, isTrue);
    await fork.close();

    final reopened = await SessionWriter.open(dir);
    addTearDown(reopened.close);

    expect(requestOf(reopened, 's1'), containsPair('state', 'failed'));
    expect(
      requestOf(reopened, 's1'),
      containsPair('reason', 'dropped: interrupted'),
    );
  });

  test('Recovery cut partway', () async {
    final writer = await createWriter(root);
    await seedExchange(writer, 1, 'go', state: 'running');
    await writer.admit('s2', 'fp-s2', details: steerDetails('x-00000001'));
    await writer.admit(
      's3',
      'fp-s3',
      details: steerDetails('x-00000001', order: 2),
    );
    final dir = writer.sessionDir;
    await writer.close();

    await expectLater(
      SessionWriter.open(
        dir,
        decorate: (inner) => HookedIo(inner)
          ..onWrite = (bytes) async {
            if (String.fromCharCodes(bytes).contains('"meta/requests/s3"')) {
              throw const FileSystemException('died');
            }
          },
      ),
      throwsA(isA<StorageError>()),
    );
    final cut = materialize(dir).tree;
    expect(
      cut.get(SessionPath.parse('meta/requests/s2')),
      containsPair('state', 'failed'),
    );
    expect(
      cut.get(SessionPath.parse('meta/requests/s3')),
      containsPair('state', 'admitted'),
    );

    final second = await SessionWriter.open(dir);
    addTearDown(second.close);

    for (final id in ['s2', 's3']) {
      final node = requestOf(second, id)!;
      expect(node['state'], 'failed');
      expect(node['reason'], 'dropped: interrupted');
      expect(node, isNot(contains('dismissed')));
    }
  });
}
