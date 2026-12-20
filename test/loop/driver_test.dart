import 'dart:async';
import 'dart:io';

import 'package:kehai/kehai.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/fake_provider.dart';
import '../support/session_support.dart';

typedef _Body = Future<ToolOutcome> Function(ToolContext context);

/// A tool whose behavior the test supplies.
final class _Tool implements Tool {
  const _Tool(this.body);

  /// A tool that settles `ok` at once.
  const _Tool.ok() : body = _ok;

  final _Body body;

  @override
  Future<ToolOutcome> run(ToolContext context, Map<String, Object?> input) =>
      body(context);
}

Future<ToolOutcome> _ok(ToolContext context) async =>
    const ToolOutcome(summary: 'ok');

/// A stage that denies every call.
final class _Deny implements CallStage {
  const _Deny();

  @override
  Future<StageOutcome> check(StageCall call, CancelToken cancel) async =>
      const StageOutcome.deny('denied by the user');
}

ToolCall _call(
  String id,
  String name, [
  String args = '{"path":"a.txt"}',
  int? index,
]) => ToolCall(callId: id, name: name, argumentsJson: args, outputIndex: index);

const _toolUse = Completed(StopReason.toolUse);
const _endTurn = Completed(StopReason.endTurn);

final class _Rig {
  _Rig(this.writer, this.io, this.runtime, this.provider, this.driver, this.ws);

  final SessionWriter writer;
  final HookedIo io;
  final ToolRuntime runtime;
  final FakeProvider provider;
  final ExchangeDriver driver;
  final Directory ws;

  Object? at(String path) => writer.tree.get(SessionPath.parse(path));

  Map<String, Object?> map(String path) => at(path)! as Map<String, Object?>;

  Map<String, Object?> exchange(int turn) =>
      map('body/exchanges/x-${turn.toString().padLeft(8, '0')}');

  Map<String, Object?> step(int turn) =>
      map('body/steps/s-${turn.toString().padLeft(8, '0')}');

  Map<String, Object?> callNode(String callId) =>
      map('body/calls/${callKey(callId)}');

  /// Submits [text] and waits for the exchange to end.
  Future<ExchangeResult> run(String text, {String id = 'r1'}) async {
    final outcome = await driver.submit(
      id: id,
      text: text,
      turn: writer.currentTurn,
    );
    return (outcome as SubmitAdmitted).done;
  }
}

Future<_Rig> _rig(
  FakeProvider provider, {
  Map<String, Tool> tools = const {},
  CallStage? gate,
  int? window,
  String? effort,
  DriverSeams seams = const DriverSeams(),
  Future<void> Function()? onRequestCaptured,
  DateTime Function()? clock,
  UserConfig config = const UserConfig(),
  bool skipFlush = false,
}) async {
  final root = await tempDir();
  final ws = Directory(p.join(root.path, 'ws'))..createSync();
  Directory(p.join(ws.path, 'lib')).createSync();
  File(p.join(ws.path, 'lib', 'a.dart')).writeAsStringSync('a');
  final (writer, io) = await createHooked(Directory(p.join(root.path, 's')));
  io.skipFlush = skipFlush;
  final runtime = await ToolRuntime.attach(
    writer,
    ResultStore(writer.sessionDir),
    workspace: ws,
    tools: tools,
    gate: gate ?? const AllowAllStage(),
    config: config,
  );
  addTearDown(runtime.close);
  final driver = ExchangeDriver(
    writer: writer,
    runtime: runtime,
    provider: provider,
    model: 'gpt-5.5',
    effort: effort,
    contextWindow: window,
    clock: clock ?? () => DateTime(2026, 10, 30, 9, 5),
    onRequestCaptured: onRequestCaptured,
    seams: seams,
  );
  return _Rig(writer, io, runtime, provider, driver, ws);
}

/// The order of the items of a request, as short strings.
List<String> _items(ModelRequest request) => [
  for (final item in request.items)
    switch (item) {
      UserMessage(:final text) when text.startsWith('<sensorium>') => 'block',
      UserMessage(:final text) => 'user:$text',
      AssistantMessage(:final text) => 'assistant:$text',
      ToolCallItem(:final callId) => 'call:$callId',
      ToolOutputItem(:final callId) => 'output:$callId',
      OpaqueReasoningItem(:final json) => 'reasoning:${json['id']}',
      OpaqueCompactionItem(:final json) => 'compaction:${json['id']}',
    },
];

ProviderFailure _failure(
  ProviderFailureKind kind, {
  String? code,
  bool sent = true,
}) => ProviderFailure(kind: kind, message: 'it failed', code: code, sent: sent);

void main() {
  group('Sensorium admission', () {
    test('removal during build removes captured step without observation or provider call', () async {
      final captured = Completer<void>();
      final release = Completer<void>();
      final provider = FakeProvider.steps([
        [const TextDelta('must not stream'), _endTurn],
      ]);
      final rig = await _rig(
        provider,
        onRequestCaptured: () async {
          captured.complete();
          await release.future;
        },
      );
      addTearDown(rig.driver.close);
      final admitted = await rig.driver.submit(
        id: 'rewind-build',
        text: 'start',
        turn: rig.writer.currentTurn,
      ) as SubmitAdmitted;
      try {
        await captured.future;
        expect(rig.step(1)['state'], 'running');
        expect(rig.step(1), isNot(contains('sensorium')));
        expect(provider.requests, isEmpty);
        // A rewind is refused while the turn runs (design D12); the owning
        // nodes are removed by plain records instead.
        await expectLater(
          rig.writer.rewind(0),
          throwsA(
            isA<SessionError>().having(
              (e) => e.reason,
              'reason',
              'cannot rewind while a turn runs',
            ),
          ),
        );
        for (final path in [
          'body/steps/s-00000001',
          'body/exchanges/x-00000001',
        ]) {
          await rig.writer.apply(
            JournalRecord(turn: rig.writer.currentTurn, path: path, op: Op.del),
          );
        }
        expect(rig.at('body/steps/s-00000001'), isNull);
        expect(rig.at('body/exchanges/x-00000001'), isNull);
      } finally {
        release.complete();
        await admitted.done;
      }
      expect(
        provider.requests,
        isEmpty,
        reason:
            'a removed owning step cannot admit or submit its captured request',
      );
      expect(
        rig.at('body/steps/s-00000001'),
        isNull,
        reason:
            'late observation/completion merges must not resurrect the step',
      );
      final replay = scanJournal(journalOf(rig.writer.sessionDir)).state
          .combined();
      expect(replay.get(SessionPath.parse('body/steps/s-00000001')), isNull);
      expect(rig.driver.busy, isFalse);
    });

    test('cancellation during build admits no observation and never calls provider', () async {
      final captured = Completer<void>();
      final release = Completer<void>();
      final provider = FakeProvider.steps([
        [const TextDelta('must not stream'), _endTurn],
      ]);
      final rig = await _rig(
        provider,
        onRequestCaptured: () async {
          captured.complete();
          await release.future;
        },
      );
      addTearDown(rig.driver.close);
      final admitted = await rig.driver.submit(
        id: 'cancel-build',
        text: 'start',
        turn: rig.writer.currentTurn,
      ) as SubmitAdmitted;
      late ExchangeResult result;
      try {
        await captured.future;
        expect(rig.step(1)['state'], 'running');
        expect(rig.step(1), isNot(contains('sensorium')));
        expect(await rig.driver.interrupt(), isTrue);
        expect(rig.driver.exchangeToken!.isCancelled, isTrue);
        expect(provider.requests, isEmpty);
      } finally {
        release.complete();
        result = await admitted.done;
      }
      expect(result.state, 'cancelled');
      expect(rig.step(1)['state'], 'cancelled');
      expect(rig.exchange(1)['state'], 'cancelled');
      expect(
        rig.map('meta/requests/cancel-build')['outcome'],
        containsPair('state', 'cancelled'),
      );
      expect(rig.step(1), isNot(contains('sensorium')));
      expect(
        provider.requests,
        isEmpty,
        reason: 'cancellation before observation admission must prevent provider.stream',
      );
      final replay = scanJournal(journalOf(rig.writer.sessionDir)).state
          .combined();
      final step =
          replay.get(SessionPath.parse('body/steps/s-00000001'))! as Map;
      expect(step['state'], 'cancelled');
      expect(step, isNot(contains('sensorium')));
      expect(rig.driver.busy, isFalse);
    });

    test('unrelated appends during build allow admission with frozen source scratch and jobs', () async {
      final captured = Completer<void>();
      final release = Completer<void>();
      final beforeTime = DateTime(2026, 10, 30, 9, 5);
      final afterTime = DateTime(2026, 10, 30, 10, 5);
      var now = beforeTime;
      var captures = 0;
      late int capturedOffset;
      late _Rig rig;
      final provider = FakeProvider((request, cancel, call) {
        final turn = call + 1;
        final step = rig.step(turn);
        expect(step['state'], 'running');
        expect(
          step['sensorium'],
          isA<Map<String, Object?>>(),
          reason: 'observation must be committed before provider.stream',
        );
        final observation = step['sensorium']! as Map<String, Object?>;
        final block = (request.items.last as UserMessage).text;
        expect(observation['text'], block);
        expect(observation['tokens'], estimateText(block));
        // The cap in force is recorded with the block (design D23).
        expect(observation['maxTokens'], SensoriumAllocations.defaultMaxTokens);
        expect(observation['mode'], 'full');
        expect((step['context']! as Map)['block'], observation['tokens']);
        final source = observation['source']! as Map;
        expect(source['turn'], turn);
        expect(
          DateTime.parse(source['time']! as String),
          call == 0 ? beforeTime : afterTime,
        );
        if (call == 0) {
          expect(source['offset'], capturedOffset);
          expect(
            rig.writer.committedLength,
            greaterThan(capturedOffset),
            reason: 'unrelated acknowledged appends are not a stale-owner condition',
          );
          expect(block, contains('captured constraint'));
          expect(block, isNot(contains('new constraint')));
          expect(block, contains('captured-command'));
          expect(block, contains('pending'));
          expect(block, isNot(contains('new-command')));
          expect(rig.at('scratch/goal'), {'value': 'new constraint'});
          expect(rig.map('jobs/j-build')['state'], 'running');
          expect(rig.map('meta/build-marker')['value'], 'unrelated');
        } else {
          expect(block, contains('new constraint'));
          expect(block, isNot(contains('captured constraint')));
          expect(block, contains('new-command'));
          expect(block, contains('running'));
          expect(block, isNot(contains('captured-command')));
        }
        final replay = scanJournal(journalOf(rig.writer.sessionDir)).state
            .combined();
        final durableStep =
            replay.get(
                  SessionPath.parse(
                    'body/steps/s-${turn.toString().padLeft(8, '0')}',
                  ),
                )!
                as Map;
        expect(
          durableStep['sensorium'],
          observation,
          reason: 'provider sees acknowledged admission, not just an in-memory snapshot',
        );
        return Stream.fromIterable([const TextDelta('done'), _endTurn]);
      });
      rig = await _rig(
        provider,
        clock: () => now,
        onRequestCaptured: () async {
          captures++;
          if (captures != 1) return;
          capturedOffset = rig.writer.committedLength;
          captured.complete();
          await release.future;
        },
      );
      addTearDown(rig.driver.close);
      await rig.writer.apply(
        rec(0, 'scratch/goal', Op.set, {'value': 'captured constraint'}),
      );
      await rig.writer.apply(
        rec(0, 'jobs/j-build', Op.set, {
          'kind': 'shell',
          'cmd': 'captured-command',
          'state': 'pending',
          'started': '2026-10-30T09:03:00Z',
        }),
      );
      final admitted = await rig.driver.submit(
        id: 'frozen-build',
        text: 'start',
        turn: rig.writer.currentTurn,
      ) as SubmitAdmitted;
      late ExchangeResult result;
      try {
        await captured.future;
        expect(provider.requests, isEmpty);
        expect(rig.step(1), isNot(contains('sensorium')));
        now = afterTime;
        await rig.writer.apply(
          rec(1, 'scratch/goal', Op.set, {'value': 'new constraint'}),
        );
        await rig.writer.apply(
          rec(1, 'jobs/j-build', Op.merge, {
            'cmd': 'new-command',
            'state': 'running',
          }),
        );
        await rig.writer.apply(
          rec(1, 'meta/build-marker', Op.set, {'value': 'unrelated'}),
        );
        expect(rig.writer.committedLength, greaterThan(capturedOffset));
      } finally {
        release.complete();
        result = await admitted.done;
      }
      expect(result.state, 'done', reason: result.reason);
      expect(provider.requests, hasLength(1));
      final originalObservation = rig.step(1)['sensorium'];
      final next = await rig.run('next request', id: 'next-build');
      expect(next.state, 'done', reason: next.reason);
      expect(provider.requests, hasLength(2));
      expect(captures, 2);
      expect(
        rig.step(1)['sensorium'],
        originalObservation,
        reason:
            'later live facts never replace a historical admitted observation',
      );
    });

    test('refused block settles step without admitted observation or provider call', () async {
      for (final malformed in [false, true]) {
        final provider = FakeProvider.steps([]);
        final rig = await _rig(
          provider,
          // Direct legacy-config seam only: the startup parser stays strict.
          config: UserConfig(
            sensorium: SensoriumSettings(maxTokens: malformed ? 1500 : 1),
          ),
        );
        addTearDown(rig.driver.close);
        final scratch = malformed
            ? <String, Object?>{
                'goal': {'unsupported': 'PRIVATE-SCRATCH'},
              }
            : <String, Object?>{
                'goal': {'value': 'keep verbatim\r\n✓'},
              };
        await rig.writer.apply(rec(0, 'scratch', Op.set, scratch));
        final result = await rig.run('build locally');
        expect(result.state, 'stopped');
        expect(rig.step(1)['state'], 'failed');
        expect(rig.exchange(1)['state'], 'stopped');
        expect(rig.step(1), isNot(contains('sensorium')));
        expect(provider.requests, isEmpty);
        final reason = rig.step(1)['reason']! as String;
        expect(reason, isNotEmpty);
        expect(reason.length, lessThanOrEqualTo(500));
        expect(reason, isNot(contains('PRIVATE-SCRATCH')));
        if (!malformed) expect(reason, isNot(contains('new session')));
        expect(rig.at('scratch'), scratch);
        // Local failure must release ownership for another explicit submit.
        final again = await rig.driver.submit(
          id: 'again',
          text: 'retry explicitly',
          turn: rig.writer.currentTurn,
        );
        expect(again, isA<SubmitAdmitted>());
        expect((await (again as SubmitAdmitted).done).state, 'stopped');
        expect(provider.requests, isEmpty);
      }
    });
  });

  group('Reasoning effort', () {
    test('tool follow-up and permitted retry keep selected effort', () async {
      for (final effort in <String?>['high', null]) {
        final provider = FakeProvider.steps([
          [_call('effort', 'read'), _toolUse],
          [Failed(_failure(ProviderFailureKind.network, sent: false))],
          [const TextDelta('ok'), _endTurn],
        ]);
        final rig = await _rig(
          provider,
          effort: effort,
          tools: {'read': const _Tool.ok()},
          seams: DriverSeams(sleep: (_) async {}),
        );
        expect((await rig.run('go')).state, 'done');
        expect(provider.requests, hasLength(3));
        expect(
          provider.requests.map((r) => r.reasoningEffort),
          everyElement(effort),
        );
        expect(identical(provider.requests[1], provider.requests[2]), isTrue);
        expect(rig.step(1), containsPair('effort', effort));
        expect(rig.step(2), containsPair('effort', effort));
      }
    });

    test(
      'invalid request for effort fails without downgrade or resend',
      () async {
        final provider = FakeProvider.steps([
          [Failed(_failure(ProviderFailureKind.invalidRequest))],
        ]);
        final rig = await _rig(provider, effort: 'high');
        final result = await rig.run('go');
        expect(result.state, 'failed');
        expect(result.reason, isNotEmpty);
        expect(rig.step(1)['failure'], containsPair('kind', 'invalid_request'));
        expect(provider.requests, hasLength(1));
        expect(provider.requests.single.reasoningEffort, 'high');
        expect(rig.step(1), containsPair('effort', 'high'));
      },
    );

    test('each step records selected effort and replay preserves it', () async {
      late _Rig rig;
      final admitted = <Map<String, Object?>>[];
      final provider = FakeProvider((request, cancel, call) {
        admitted.add(rig.step(call + 1));
        return Stream.fromIterable(
          call == 0
              ? <ProviderEvent>[_call('effort', 'read'), _toolUse]
              : <ProviderEvent>[const TextDelta('ok'), _endTurn],
        );
      });
      rig = await _rig(
        provider,
        effort: 'high',
        tools: {'read': const _Tool.ok()},
      );
      await rig.run('go');
      expect(admitted, hasLength(2));
      for (final step in admitted) {
        expect(step, containsPair('state', 'running'));
        expect(step, containsPair('effort', 'high'));
      }
      final replay = scanJournal(journalOf(rig.writer.sessionDir)).state
          .combined();
      expect(replay.toJson(), rig.writer.tree.toJson());
      final fork = await rig.writer.fork(1);
      final forked = await SessionWriter.open(fork.childDir);
      addTearDown(forked.close);
      expect(
        forked.tree.get(SessionPath.parse('body/steps/s-00000001')),
        containsPair('effort', 'high'),
      );
      expect(
        forked.tree.get(SessionPath.parse('body/steps/s-00000002')),
        isNull,
      );
      await rig.writer.rewind(1);
      expect(rig.step(1), containsPair('effort', 'high'));
      expect(rig.at('body/steps/s-00000002'), isNull);
    });

    test(
      'local overflow retains explicit null effort without request',
      () async {
        final provider = FakeProvider.steps(const [], estimator: (_) => 280000);
        final rig = await _rig(provider, window: 272000);
        expect((await rig.run('big')).state, 'stopped');
        expect(provider.requests, isEmpty);
        expect(rig.step(1), containsPair('effort', null));
      },
    );

    test('resume finalization preserves admitted effort without resend', () async {
      late _Rig rig;
      late Map<String, Object?> admission;
      final provider = FakeProvider((request, cancel, call) {
        admission = rig.step(1);
        return Stream.fromIterable([const TextDelta('ok'), _endTurn]);
      });
      rig = await _rig(provider, effort: 'medium');
      await rig.run('go');
      // Restore exactly the admission snapshot to simulate an interrupted run.
      await rig.writer.apply(
        rec(1, 'body/steps/s-00000001', Op.set, admission),
      );
      await rig.writer.apply(
        rec(1, 'body/exchanges/x-00000001', Op.merge, {'state': 'running'}),
      );
      await rig.runtime.close();
      await rig.driver.close();
      await rig.writer.close();
      final writer = await SessionWriter.open(rig.writer.sessionDir);
      addTearDown(writer.close);
      final runtime = await ToolRuntime.attach(
        writer,
        ResultStore(writer.sessionDir),
        workspace: rig.ws,
        gate: const AllowAllStage(),
      );
      addTearDown(runtime.close);
      final resumed = ExchangeDriver(
        writer: writer,
        runtime: runtime,
        provider: provider,
        model: 'gpt-5.5',
      );
      addTearDown(resumed.close);
      expect(await resumed.finalizeUnfinished(), 1);
      final step = writer.tree.get(SessionPath.parse('body/steps/s-00000001'));
      expect(step, containsPair('effort', 'medium'));
      expect(step, containsPair('state', 'cancelled'));
      expect(provider.requests, hasLength(1), reason: 'recovery never resends');
      expect(
        scanJournal(journalOf(writer.sessionDir)).state.combined().toJson(),
        writer.tree.toJson(),
      );
    });
  });

  group('Exchanges and steps', () {
    test('prompt answered after one ls round records two steps on consecutive '
        'turns', () async {
      final provider = FakeProvider.steps([
        [
          _call('c1', 'ls', '{"path":"lib"}'),
          const Usage(input: 100, output: 10),
          _toolUse,
        ],
        [const TextDelta('Done.'), _endTurn],
      ]);
      final rig = await _rig(provider);

      final result = await rig.run('list lib');

      expect(result.state, 'done');
      expect(rig.step(1)['state'], 'completed');
      expect(rig.step(2)['state'], 'completed');
      expect(rig.step(1)['exchange'], 'x-00000001');
      expect(rig.step(1)['usage'], {'input': 100, 'output': 10});
      expect(rig.step(1)['stop'], 'tool_use');
      expect(rig.step(1)['model'], 'gpt-5.5');
      expect(rig.step(1)['instructions'], {
        'version': instructionsVersion,
        'context': rig.exchange(1)['context'],
        'role': null,
      });
      expect(rig.exchange(1)['context'], isA<String>());
      expect(rig.step(1)['attempts'], 1);
      expect(rig.step(1)['context'], containsPair('estimated', true));
      expect(rig.callNode('c1')['status'], 'settled');
      expect(rig.exchange(1), containsPair('state', 'done'));
      expect(rig.exchange(1), containsPair('first', 1));
      expect(rig.exchange(1), containsPair('last', 2));
      expect(rig.map('meta/requests/r1'), containsPair('state', 'completed'));
      expect(rig.map('meta/requests/r1')['outcome'], {
        'exchange': 'x-00000001',
        'state': 'done',
      });
      expect(_items(provider.requests[0]), ['user:list lib', 'block']);
      expect(_items(provider.requests[1]), [
        'user:list lib',
        'call:c1',
        'output:c1',
        'block',
      ]);
    });

    test(
      'second prompt while running is refused busy and records nothing',
      () async {
        final reached = Completer<void>();
        final release = Completer<void>();
        final provider = FakeProvider.steps([
          [const TextDelta('hi'), _endTurn],
        ]);
        final rig = await _rig(
          provider,
          seams: DriverSeams(
            beforeStepCommit: (turn) async {
              reached.complete();
              await release.future;
            },
          ),
        );

        final first = await rig.driver.submit(
          id: 'r1',
          text: 'one',
          turn: rig.writer.currentTurn,
        );
        await reached.future;
        final second = await rig.driver.submit(
          id: 'r2',
          text: 'two',
          turn: rig.writer.currentTurn,
        );

        expect(second, isA<SubmitBusy>());
        expect(rig.at('meta/requests/r2'), isNull);
        expect(rig.map('body/exchanges'), hasLength(1));
        expect(rig.driver.busy, isTrue);
        release.complete();
        final result = await (first as SubmitAdmitted).done;
        expect(result.state, 'done');
        expect(provider.requests, hasLength(1));
        expect(rig.driver.busy, isFalse);
      },
    );

    test(
      'a repeated, colliding or stale submit is answered without running',
      () async {
        final provider = FakeProvider.steps([
          [const TextDelta('hi'), _endTurn],
        ]);
        final rig = await _rig(provider);
        await rig.run('one');
        final turn = rig.writer.currentTurn;

        final repeated = await rig.driver.submit(
          id: 'r1',
          text: 'one',
          turn: 0,
        );
        final collided = await rig.driver.submit(
          id: 'r1',
          text: 'two',
          turn: 0,
        );
        final stale = await rig.driver.submit(
          id: 'r2',
          text: 'x',
          turn: turn - 1,
        );

        expect((repeated as SubmitDuplicate).state, 'completed');
        expect(collided, isA<SubmitCollision>());
        expect((stale as SubmitStale).turn, turn);
        expect(rig.at('meta/requests/r2'), isNull);
        expect(provider.requests, hasLength(1));
      },
    );

    test('the context window prefers the configuration, then the backend', () {
      const infos = [
        ModelInfo(id: 'm', name: 'M', contextWindow: 272000),
        ModelInfo(id: 'n', name: 'N'),
      ];
      const config = UserConfig(contextWindows: {'m': 100000});

      expect(resolveContextWindow(config, 'm', infos), 100000);
      expect(resolveContextWindow(const UserConfig(), 'm', infos), 272000);
      expect(resolveContextWindow(const UserConfig(), 'n', infos), isNull);
      expect(resolveContextWindow(const UserConfig(), 'zz', infos), isNull);
    });
  });

  group('Conversation recorded in the tree', () {
    test(
      'step output commits text, reasoning and calls in output-index order',
      () async {
        final provider = FakeProvider.steps([
          [
            _call('b', 'ls', '{"path":"lib"}', 3),
            const ReasoningSummaryDelta('thinking', outputIndex: 1),
            const OpaqueItem({
              'id': 'rs1',
              'type': 'reasoning',
            }, outputIndex: 1),
            const TextDelta('Read', outputIndex: 0),
            _call('a', 'ls', '{"path":"."}', 2),
            const TextDelta('ing.', outputIndex: 0),
            const TextDelta(' tail'),
            _toolUse,
          ],
          [const TextDelta('ok'), _endTurn],
        ]);
        final rig = await _rig(provider);
        final events = <(int, String, String)>[];
        rig.driver.deltas.listen((d) => events.add((d.turn, d.kind, d.delta)));

        await rig.run('go');

        expect(rig.step(1)['output'], [
          {'type': 'text', 'text': 'Reading.'},
          {
            'type': 'reasoning',
            'item': {'id': 'rs1', 'type': 'reasoning'},
          },
          {
            'type': 'call',
            'call': callKey('a'),
            'callId': 'a',
            'name': 'ls',
            'arguments': '{"path":"."}',
          },
          {
            'type': 'call',
            'call': callKey('b'),
            'callId': 'b',
            'name': 'ls',
            'arguments': '{"path":"lib"}',
          },
          {'type': 'text', 'text': ' tail'},
        ]);
        expect(_items(provider.requests[1]), [
          'user:go',
          'assistant:Reading.',
          'reasoning:rs1',
          'call:a',
          'output:a',
          'call:b',
          'output:b',
          'assistant: tail',
          'block',
        ]);
        expect(events, [
          (1, 'reasoning', 'thinking'),
          (1, 'text', 'Read'),
          (1, 'text', 'ing.'),
          (1, 'text', ' tail'),
          (2, 'text', 'ok'),
        ]);
      },
    );
  });

  group('Tool calls of a step', () {
    test('three read calls overlap and the next step waits for all', () async {
      var started = 0;
      var running = 0;
      var peak = 0;
      final allStarted = Completer<void>();
      final releaseThird = Completer<void>();
      final provider = FakeProvider.steps([
        [
          _call('r1', 'read'),
          _call('r2', 'read'),
          _call('r3', 'read'),
          _toolUse,
        ],
        [const TextDelta('done'), _endTurn],
      ]);
      final rig = await _rig(
        provider,
        tools: {
          'read': _Tool((context) async {
            started++;
            running++;
            if (running > peak) peak = running;
            if (started == 3) allStarted.complete();
            await allStarted.future;
            if (context.callId == 'r3') await releaseThird.future;
            running--;
            return const ToolOutcome(summary: 'read ok');
          }),
        },
      );

      final done = rig.run('read three');
      await allStarted.future;
      for (var i = 0; i < 20; i++) {
        await Future<void>.delayed(Duration.zero);
      }
      expect(provider.requests, hasLength(1));
      releaseThird.complete();
      await done;

      expect(peak, 3);
      expect(provider.requests, hasLength(2));
      expect(_items(provider.requests[1]), [
        'user:read three',
        'call:r1',
        'output:r1',
        'call:r2',
        'output:r2',
        'call:r3',
        'output:r3',
        'block',
      ]);
    });

    test('128 calls under slowed flushes all get terminal nodes and no writer '
        'busy', () async {
      final provider = FakeProvider.steps([
        [for (var i = 0; i < 128; i++) _call('k$i', 'read'), _toolUse],
        [const TextDelta('done'), _endTurn],
      ]);
      final rig = await _rig(
        provider,
        tools: {'read': const _Tool.ok()},
        skipFlush: true,
      );
      rig.io.beforeFlush = () =>
          Future<void>.delayed(const Duration(milliseconds: 1));

      final result = await rig.run('many');

      expect(result.state, 'done');
      final nodes = [for (var i = 0; i < 128; i++) rig.callNode('k$i')];
      expect(
        nodes.map((n) => n['status']),
        everyElement(isIn(['settled', 'failed'])),
      );
      expect(nodes.where((n) => n['status'] == 'settled'), hasLength(40));
      final busy = nodes.where((n) => n['reason'] == 'tool busy');
      expect(busy, hasLength(88));
      expect(busy.map((n) => n['status']), everyElement('failed'));
      final items = provider.requests[1].items;
      expect(items.whereType<ToolCallItem>(), hasLength(128));
      expect(items.whereType<ToolOutputItem>(), hasLength(128));
    });

    test(
      'denied bash call sends its envelope and the exchange continues',
      () async {
        final provider = FakeProvider.steps([
          [_call('c1', 'bash', '{"command":"rm -rf build"}'), _toolUse],
          [const TextDelta('understood'), _endTurn],
        ]);
        final rig = await _rig(provider, gate: const _Deny());

        final result = await rig.run('clean up');

        expect(result.state, 'done');
        expect(rig.callNode('c1')['status'], 'settled');
        expect(rig.callNode('c1')['envelope'], 'denied');
        final output = provider.requests[1].items
            .whereType<ToolOutputItem>()
            .single;
        expect(output.output, startsWith('[bash denied]'));
        expect(output.output, contains('denied by the user'));
      },
    );
  });

  group('Context overflow', () {
    test('estimate over a known window stops before sending', () async {
      final provider = FakeProvider.steps(const [], estimator: (_) => 280000);
      final rig = await _rig(provider, window: 272000);

      final result = await rig.run('big');

      expect(provider.requests, isEmpty);
      expect(result.state, 'stopped');
      const message =
          'context overflow: ~280k of 272k tokens; '
          'rewind or start a new session';
      expect(result.reason, message);
      expect(rig.exchange(1), containsPair('state', 'stopped'));
      expect(rig.exchange(1), containsPair('reason', message));
      expect(rig.step(1)['state'], 'failed');
      expect(rig.map('meta/requests/r1'), containsPair('state', 'completed'));
    });

    test(
      'provider context_overflow stops the exchange without retry',
      () async {
        final provider = FakeProvider.steps([
          [Failed(_failure(ProviderFailureKind.contextOverflow))],
        ]);
        final rig = await _rig(provider);

        final result = await rig.run('big');

        expect(provider.requests, hasLength(1));
        expect(result.state, 'stopped');
        expect(result.reason, startsWith('context overflow'));
        expect(rig.step(1)['state'], 'failed');
        expect(rig.step(1)['attempts'], 1);
        expect(
          rig.step(1)['failure'],
          containsPair('kind', 'context_overflow'),
        );
      },
    );
  });

  test('a failed step keeps the usage the provider reported', () async {
    final provider = FakeProvider.steps([
      [
        const TextDelta('par'),
        const Usage(input: 120, output: 7),
        Failed(
          _failure(ProviderFailureKind.protocol, code: 'response_output_limit'),
        ),
      ],
    ]);
    final rig = await _rig(provider);

    final result = await rig.run('cut short');

    expect(result.state, 'failed');
    expect(rig.step(1)['state'], 'failed');
    expect(rig.step(1)['usage'], {'input': 120, 'output': 7});
  });

  group('Step output limit', () {
    test(
      'response_output_limit fails the step with its partial text',
      () async {
        final provider = FakeProvider.steps([
          [
            for (var i = 0; i < 1000; i++) const TextDelta('abcdefgh'),
            Failed(
              _failure(
                ProviderFailureKind.protocol,
                code: 'response_output_limit',
              ),
            ),
          ],
        ]);
        final rig = await _rig(provider);

        final result = await rig.run('write forever');

        expect(result.state, 'failed');
        expect(result.reason, 'step output limit (4 MiB)');
        expect(rig.step(1)['state'], 'failed');
        expect(rig.step(1)['reason'], 'step output limit (4 MiB)');
        expect(rig.step(1)['partial'], 'abcdefgh' * 1000);
        expect(rig.step(1).containsKey('output'), isFalse);
        expect(rig.exchange(1), containsPair('state', 'failed'));
        expect(provider.requests, hasLength(1));
      },
    );

    test('held calls over 4 MiB fail the step and none runs', () async {
      final ran = <String>[];
      final provider = FakeProvider.steps([
        [
          // The adapter discards held calls; the driver must not run one even
          // if a call event arrived before the failure.
          _call('held', 'read'),
          Failed(
            _failure(
              ProviderFailureKind.protocol,
              code: 'response_output_limit',
            ),
          ),
        ],
      ]);
      final rig = await _rig(
        provider,
        tools: {
          'read': _Tool((context) async {
            ran.add(context.callId);
            return const ToolOutcome(summary: 'ok');
          }),
        },
      );

      final result = await rig.run('five big calls');

      expect(result.state, 'failed');
      expect(rig.step(1)['reason'], 'step output limit (4 MiB)');
      expect(ran, isEmpty);
      expect(rig.at('body/calls'), isNull);
    });

    test('3 MiB reply completes whole', () async {
      const chunk = 64 * 1024;
      final piece = 'x' * chunk;
      final provider = FakeProvider.steps([
        [for (var i = 0; i < 48; i++) TextDelta(piece), _endTurn],
      ]);
      final rig = await _rig(provider, skipFlush: true);

      final result = await rig.run('long answer');

      expect(result.state, 'done');
      final output = rig.step(1)['output']! as List<Object?>;
      final text = (output.single! as Map<String, Object?>)['text']! as String;
      expect(text.length, 3 * 1024 * 1024);
      expect(rig.step(1)['state'], 'completed');
    });
  });

  group('Step limit', () {
    test(
      '200th step\'s calls settle then the exchange stops at step limit',
      () async {
        final provider = FakeProvider(
          (request, cancel, call) =>
              Stream.fromIterable([_call('s$call', 'read'), _toolUse]),
        );
        final rig = await _rig(
          provider,
          tools: {'read': const _Tool.ok()},
          skipFlush: true,
        );

        final result = await rig.run('loop forever');

        expect(result.state, 'stopped');
        expect(result.reason, 'step limit (200)');
        expect(provider.requests, hasLength(200));
        expect(rig.map('body/steps'), hasLength(200));
        expect(rig.callNode('s199')['status'], 'settled');
        expect(rig.exchange(1), containsPair('reason', 'step limit (200)'));
      },
      timeout: const Timeout(Duration(minutes: 3)),
    );

    test('three-step exchange records no step limit', () async {
      final provider = FakeProvider.steps([
        [_call('a', 'read'), _toolUse],
        [_call('b', 'read'), _toolUse],
        [const TextDelta('done'), _endTurn],
      ]);
      final rig = await _rig(provider, tools: {'read': const _Tool.ok()});

      final result = await rig.run('three steps');

      expect(result.state, 'done');
      expect(result.reason, isNull);
      expect(rig.exchange(1).containsKey('reason'), isFalse);
      expect(rig.map('body/steps'), hasLength(3));
    });
  });
}
