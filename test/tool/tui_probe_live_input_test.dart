import 'dart:async';

import 'package:kehai/src/tui/input/events.dart';
import 'package:test/test.dart';

import '../../tool/src/tui_probe/binding.dart';
import '../../tool/src/tui_probe/keys.dart';
import '../../tool/src/tui_probe/live_input.dart';

void main() {
  test(
    'closing after the chord run returns, so the result is written',
    () async {
      // The keys run reads through an iterator; closing must not wait for
      // that iterator to take the end of the stream.
      final batches = StreamController<List<InputToken>>();
      final input = LiveInput.fromBatches(batches.stream, LoggedOutput((_) {}));
      batches.add([
        BytesToken.of(const [0x0d]),
      ]);
      final results = await collectLive(
        input,
        wait: const Duration(milliseconds: 20),
      );
      expect(results.first.bytes, [0x0d]);
      await input.close().timeout(const Duration(seconds: 5));
      await batches.close();
    },
  );

  test('closing while an iterator is paused on the events returns', () async {
    final batches = StreamController<List<InputToken>>();
    final input = LiveInput.fromBatches(batches.stream, LoggedOutput((_) {}));
    final events = StreamIterator(input.events);
    batches.add([
      BytesToken.of(const [0x61]),
    ]);
    expect(await events.moveNext(), isTrue);
    await input.close().timeout(const Duration(seconds: 5));
    await batches.close();
  });

  test(
    'the clipped rows check passes on what the render object paints',
    () async {
      final rows = ((await clippedRowsCheck())['rows'] as List).cast<String>();
      expect(clippedRowsPass(rows), isTrue, reason: '$rows');
      // Unclipped, shifted or short output fails.
      expect(
        clippedRowsPass([for (var i = 3; i < 9; i++) 'row $i ${'#' * 30}']),
        isFalse,
      );
      expect(
        clippedRowsPass([for (var i = 2; i < 8; i++) 'row $i ${'#' * 14}']),
        isFalse,
      );
      expect(clippedRowsPass([...rows.take(4), '', '']), isFalse);
    },
  );
}
