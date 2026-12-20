import 'package:kehai/kehai.dart';
import 'package:test/test.dart';

import '../support/fake_provider.dart';
import '../support/gated_sink.dart';
import '../support/rpc_support.dart';
import '../support/selection_support.dart';
import '../support/session_support.dart';

final class _Rig {
  _Rig(this.rig, this.gate);

  final RpcRig rig;
  final GatedSink gate;

  static Future<_Rig> start(
    List<List<ProviderEvent>> steps, {
    Map<String, Tool> tools = const {},
    PumpLimits limits = const PumpLimits(batch: 1, droppable: 256 * 1024),
  }) async {
    late GatedSink gate;
    final rig = await rpcRig(
      FakeProvider.steps(steps),
      tools: tools,
      effort: 'medium',
      limits: limits,
      output: (sink) => gate = GatedSink(sink),
    );
    await rig.nextOfType('snapshot');
    return _Rig(rig, gate);
  }

  int get counter => rig.driver.selection.selection;

  /// Sends an effort-only select and waits for its reply.
  Future<Map<String, Object?>> select(String effort) async {
    final from = rig.events.length;
    rig.send({'type': 'select', 'effort': effort});
    return rig.answerTo('select', from: from);
  }

  /// Raises the selection counter to [n] with effort-only selects.
  Future<void> selectUntil(int n) async {
    while (counter < n) {
      await select(counter.isEven ? 'high' : 'low');
    }
  }

  void submit(String id) => rig.send({
    'type': 'submit',
    'id': id,
    'text': 'go $id',
    'turn': rig.writer.currentTurn,
  });

  Future<void> settled(String id) => until(() {
    final node = rig.writer.tree.get(SessionPath.parse('meta/requests/$id'));
    return node is Map && node['state'] == 'completed' && !rig.driver.busy;
  });

  List<Map<String, Object?>> get statuses => rig.ofType('compaction_status');

  /// Makes the pump replace what it holds with a snapshot, without a commit.
  void overflow() {
    for (var i = 0; i < 40; i++) {
      rig.answerer.progress('text', 'x' * 8192);
    }
  }
}

bool _exchangeEnd(String text) =>
    text.contains('"path":"body/exchanges/') && text.contains('"state":"done"');

void main() {
  test('Switch accepted before the exchange ends', () async {
    late _Rig r;
    r = await _Rig.start(
      [
        [callOf('c1', 'read', '{"path":"a.txt"}'), toolUse],
        textOnly('done'),
      ],
      tools: {
        'read': HookTool((_) async {
          await r.select('high');
        }),
      },
    );
    await r.selectUntil(3);
    r.submit('r1');
    await r.settled('r1');
    final status = await r.rig.nextOfType('compaction_status');

    expect(status['selection'], 4);
    final end = r.rig
        .ofType('update')
        .lastWhere(
          (e) => (e['record']! as Map)['path'].toString().startsWith(
            'body/exchanges/',
          ),
        );
    expect(status['offset'], greaterThanOrEqualTo(end['offset']! as int));
    expect(status['offset'], lessThanOrEqualTo(r.rig.writer.committedLength));
  });

  test('Switch accepted while a status is being written', () async {
    final r = await _Rig.start([textOnly('done')]);
    await r.selectUntil(3);
    final held = r.gate.holdWhen((text) => text.contains('compaction_status'));
    r.submit('r1');
    await held.reached;
    r.rig.send({'type': 'select', 'effort': 'high'});
    await until(() => r.counter == 4);
    final before = r.rig.events.length;
    held.release();
    final reply = await r.rig.answerTo('select', from: before);
    final status = r.statuses.last;

    expect(r.rig.events.indexOf(status), lessThan(r.rig.events.indexOf(reply)));
    expect(status['selection'], 3);
    expect(reply['selection'], 4);
    expect(reply['offset'], greaterThanOrEqualTo(status['offset']! as int));
  });

  test('Two statuses for one selection', () async {
    final r = await _Rig.start([textOnly('one'), textOnly('two')]);
    await r.selectUntil(4);
    r.submit('r1');
    await r.settled('r1');
    await r.rig.nextOfType('compaction_status');
    // The second status is materialized after its request is recorded.
    final held = r.gate.holdWhen(_exchangeEnd);
    r.submit('r2');
    await held.reached;
    await r.settled('r2');
    held.release();
    await until(() => r.statuses.length == 2);
    final [first, second] = r.statuses;
    expect(first['selection'], 4);
    expect(second['selection'], 4);
    expect(second['offset'], greaterThan(first['offset']! as int));

    final waiting = r.gate.holdNext();
    r.rig.send({'type': 'status', 'id': 'r2'});
    await waiting.reached;
    r.overflow();
    final from = r.rig.events.length;
    waiting.release();
    final snapshot = await r.rig.nextOfType('snapshot', from: from);
    expect(snapshot['selection'], 4);
    expect(snapshot['offset'], second['offset']);
  });

  test('Commit between a status and a replacement snapshot', () async {
    final r = await _Rig.start([textOnly('one')]);
    await r.selectUntil(4);
    r.submit('r1');
    await r.settled('r1');
    final status = await r.rig.nextOfType('compaction_status');
    final waiting = r.gate.holdNext();
    r.rig.send({'type': 'status', 'id': 'r1'});
    await waiting.reached;
    r.overflow();
    // A background job's record.
    await r.rig.writer.apply(rec(1, 'body/background', Op.set, 'done'));
    final from = r.rig.events.length;
    waiting.release();
    final snapshot = await r.rig.nextOfType('snapshot', from: from);

    expect(snapshot['selection'], 4);
    expect(snapshot['offset'], greaterThan(status['offset']! as int));
    expect(snapshot['offset'], r.rig.writer.committedLength);
    expect(((snapshot['tree']! as Map)['body']! as Map)['background'], 'done');
    expect((snapshot['compaction']! as Map)['model'], 'gpt-5.5');
  });

  test(
    'Selection changes while an exchange-end status waits in the pump',
    () async {
      final r = await _Rig.start([textOnly('one')]);
      await r.selectUntil(4);
      final held = r.gate.holdWhen(_exchangeEnd);
      r.submit('r1');
      await held.reached;
      r.rig.send({'type': 'select', 'effort': 'xhigh'});
      await until(() => r.counter == 5);
      await r.settled('r1');
      final committed = r.rig.writer.committedLength;
      held.release();
      final status = await r.rig.nextOfType('compaction_status');

      expect(status['selection'], 5);
      expect(status['offset'], committed);
    },
  );

  test('Exchange-end status discarded before materialization', () async {
    final r = await _Rig.start([textOnly('one')]);
    await r.selectUntil(4);
    final held = r.gate.holdWhen(_exchangeEnd);
    r.submit('r1');
    await held.reached;
    await r.settled('r1');
    r.overflow();
    await r.rig.writer.apply(rec(2, 'body/background', Op.set, 'done'));
    final from = r.rig.events.length;
    held.release();
    final snapshot = await r.rig.nextOfType('snapshot', from: from);

    expect(r.statuses, isEmpty);
    expect(snapshot['selection'], 4);
    expect(snapshot['offset'], r.rig.writer.committedLength);
    expect(((snapshot['tree']! as Map)['body']! as Map)['background'], 'done');
  });
}
