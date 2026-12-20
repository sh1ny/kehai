import 'dart:async';

import 'package:kehai/kehai.dart';
import 'package:test/test.dart';

import '../support/fake_provider.dart';
import '../support/loop_support.dart';
import '../support/rpc_support.dart';
import '../support/selection_support.dart';
import '../support/session_support.dart';

const _sol = 'gpt-6.1-sol';
const _astra = 'gpt-6.3-astra';
const _models = [
  ModelInfo(id: _sol, name: 'sol'),
  ModelInfo(id: _astra, name: 'astra'),
];
const _refusal =
    'cannot switch model: history is compacted under gpt-6.1-sol; '
    'start a new session';

/// A rig with one exchange recorded under sol at turn 1, a boundary made
/// under sol at turn 2 and, at turn 3, that boundary's step removed again.
Future<(RpcRig, HookedIo)> _rig() async {
  late HookedIo io;
  final rig = await rpcRig(
    FakeProvider.steps([textOnly('one'), textOnly('two')]),
    model: _sol,
    models: _models,
    hooked: (hooked) => io = hooked,
  );
  await rig.nextOfType('snapshot');
  rig.send({'type': 'submit', 'id': 'r1', 'text': 'go', 'turn': 0});
  await rig.requestSettled('r1');
  await seedBoundary(
    rig.writer,
    2,
    exchange: 1,
    model: _sol,
    lineage: recordedLineage(rig.writer, 1),
  );
  await rig.writer.apply(rec(3, 'body/steps/s-${pad8(2)}', Op.del, null));
  return (rig, io);
}

Future<void> _select(RpcRig rig, String model) async {
  final from = rig.events.length;
  rig.send({'type': 'select', 'model': model});
  expect((await rig.answerTo('select', from: from))['type'], 'reply');
}

void main() {
  test('Submit after a rewind invalidates a switch', () async {
    final (rig, _) = await _rig();
    await _select(rig, _astra);
    await rig.writer.rewind(2);

    final from = rig.events.length;
    rig.send({
      'type': 'submit',
      'id': 'r2',
      'text': 'again',
      'turn': rig.writer.currentTurn,
    });
    final answer = await rig.answerTo('r2', from: from);
    expect(answer['type'], 'error');
    expect(answer['message'], _refusal);
    expect(rig.writer.tree.get(SessionPath.parse('meta/requests/r2')), isNull);
    expect(rig.driver.selection.model, _astra);
    expect(rig.driver.selection.selection, 1);
  });

  for (final (name, target, outcome) in [
    ('compatible', 1, isA<SubmitStale>()),
    (
      'compacted',
      2,
      isA<SubmitRefused>().having((r) => r.message, 'message', _refusal),
    ),
  ]) {
    test('Rewind committing while a submit checks ($name)', () async {
      final (rig, io) = await _rig();
      await _select(rig, _astra);
      final reached = Completer<void>();
      final release = Completer<void>();
      io.beforeFlush = () async {
        io.beforeFlush = null;
        reached.complete();
        await release.future;
      };
      final rewind = rig.writer.rewind(target);
      await reached.future;

      final submitted = rig.driver.submit(
        id: 'r2',
        text: 'again',
        turn: rig.writer.currentTurn,
      );
      release.complete();
      await rewind;

      expect(await submitted, outcome);
      expect(
        rig.writer.tree.get(SessionPath.parse('meta/requests/r2')),
        isNull,
      );
    });
  }

  test('Rewind leaves a compatible boundary', () async {
    final (rig, _) = await _rig();
    await rig.writer.rewind(2);

    final from = rig.events.length;
    rig.send({
      'type': 'submit',
      'id': 'r2',
      'text': 'again',
      'turn': rig.writer.currentTurn,
    });
    final answer = await rig.answerTo('r2', from: from);
    expect(answer['type'], 'reply');
    expect(answer['state'], 'admitted');
  });
}
