import 'package:kehai/kehai.dart';
import 'package:test/test.dart';

import '../../support/steering_support.dart';

// turn-steering → Steer admission.
void main() {
  test('Same id, other submit', () async {
    final tool = GatedTool();
    final rig = await SteerRig.create(
      [callStep('c1'), textOnly('done')],
      tools: {'read': tool},
    );
    addTearDown(rig.close);
    await rig.start('r1', 'go');
    await tool.started.future;
    expect(await rig.steer('s1', 'fix it'), isA<SteerAdmitted>());
    final records = journalRecords(rig.writer).length;

    final again = await rig.steer('s1', 'fix it', request: 'r2');

    expect(again, isA<SteerCollision>());
    expect(journalRecords(rig.writer), hasLength(records));
    tool.gate.complete();
    await rig.admitted.done;
  });

  test('Delayed steer after the key was reused', () async {
    final tool = GatedTool();
    final rig = await SteerRig.create(
      [textOnly('first'), callStep('c1'), textOnly('done')],
      tools: {'read': tool},
    );
    addTearDown(rig.close);
    final first = await rig.start('r1', 'one');
    await first.done;
    await rig.writer.rewind(0);
    final second = await rig.start('r2', 'two');
    expect(second.exchange, first.exchange);
    await tool.started.future;
    final records = journalRecords(rig.writer).length;

    final late = await rig.steer(
      's1',
      'old',
      exchange: first.exchange,
      request: 'r1',
    );

    expect(
      late,
      isA<SteerRefused>().having(
        (r) => r.message,
        'message',
        'stale: ${second.exchange} is running',
      ),
    );
    expect(journalRecords(rig.writer), hasLength(records));
    expect(rig.req('s1'), isNull);
    tool.gate.complete();
    await second.done;
    expect(rig.steeredTexts, isEmpty);
  });

  test('Idle engine', () async {
    final rig = await SteerRig.create([textOnly('done')]);
    addTearDown(rig.close);
    await (await rig.start('r1', 'go')).done;
    final records = journalRecords(rig.writer).length;

    final outcome = await rig.steer('s1', 'late');

    expect(
      outcome,
      isA<SteerRefused>().having(
        (r) => r.message,
        'message',
        'idle: no exchange is running',
      ),
    );
    expect(journalRecords(rig.writer), hasLength(records));
  });

  test('Stale exchange', () async {
    final tool = GatedTool();
    final rig = await SteerRig.create(
      [callStep('c1'), textOnly('done')],
      tools: {'read': tool},
    );
    addTearDown(rig.close);
    await rig.start('r1', 'go');
    await tool.started.future;
    final records = journalRecords(rig.writer).length;

    final outcome = await rig.steer('s1', 'x', exchange: 'x-00000012');

    expect(
      outcome,
      isA<SteerRefused>().having(
        (r) => r.message,
        'message',
        'stale: ${rig.admitted.exchange} is running',
      ),
    );
    expect(journalRecords(rig.writer), hasLength(records));
    tool.gate.complete();
    await rig.admitted.done;
  });

  test('Too many queued steers', () async {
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
    final records = journalRecords(rig.writer).length;

    final outcome = await rig.steer('s17', 'one too many');

    expect(
      outcome,
      isA<SteerRefused>().having(
        (r) => r.message,
        'message',
        'too many queued steers',
      ),
    );
    expect(journalRecords(rig.writer), hasLength(records));
    expect(rig.req('s17'), isNull);
    tool.gate.complete();
    await rig.admitted.done;
    expect(rig.steeredTexts.single, hasLength(16));
  });
}
