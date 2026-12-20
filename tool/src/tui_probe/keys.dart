/// `keys`: every chord of the key map through the production decoder and
/// router, recording the action it reaches in each layer (gate G2).
library;

import 'dart:async';
import 'dart:convert';

import 'package:kehai/src/tui/input/events.dart';
import 'package:kehai/src/tui/keys/key_map.dart';

import 'evidence.dart';
import 'live_input.dart';

/// Hex text of [bytes].
String hex(List<int> bytes) =>
    bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

/// Bytes of [text] written by [hex].
List<int> unhex(String text) => [
  for (var i = 0; i + 1 < text.length; i += 2)
    int.parse(text.substring(i, i + 2), radix: 16),
];

/// What one chord produced.
final class ChordResult {
  ChordResult(this.chord, this.bytes, this.events);

  final Chord chord;
  final List<int> bytes;
  final List<InputEvent> events;

  KeyEvent? get key {
    final keys = events.whereType<KeyEvent>().toList();
    return keys.length == 1 ? keys.single : null;
  }
}

/// A key's identity without its timing.
String identity(KeyEvent e) =>
    '${e.key.name}:${e.char ?? ''}:${e.shift ? 'S' : ''}'
    '${e.alt ? 'A' : ''}${e.ctrl ? 'C' : ''}';

/// Collects each chord's bytes and events from the live terminal.
Future<List<ChordResult>> collectLive(
  LiveInput input, {
  Duration wait = const Duration(seconds: 30),
}) async {
  final queue = StreamIterator(input.events);
  final results = <ChordResult>[];
  // A read that timed out stays pending and serves the next chord: the
  // iterator allows one read at a time.
  Future<bool>? pending;
  for (final chord in qualifiedChords) {
    input.output.write('\r\x1b[2Kpress ${chord.name} (waits 30 s)');
    ProbeEvent? first;
    final events = <InputEvent>[];
    final deadline = DateTime.now().add(wait);
    while (true) {
      final left = deadline.difference(DateTime.now());
      if (left.isNegative) break;
      bool more;
      try {
        more = await (pending ??= queue.moveNext()).timeout(left);
        pending = null;
      } on TimeoutException {
        break;
      }
      if (!more) break;
      final e = queue.current;
      if (e.event is ResizeEvent || e.event is FocusEvent) continue;
      first ??= e;
      if (!identical(e.bytes, first.bytes)) break;
      events.add(e.event);
      // A chord's events come from one batch; stop at its last event.
      if (e.event is KeyEvent || e.event is PasteEvent) break;
    }
    results.add(ChordResult(chord, first?.bytes ?? const [], events));
  }
  await queue.cancel();
  input.output.write('\r\x1b[2K');
  return results;
}

/// Decodes recorded chord bytes, as `--record` wrote them.
List<ChordResult> collectRecorded(Map<String, Object?> recording) {
  final chords = (recording['chords'] as Map).cast<String, String>();
  return [
    for (final chord in qualifiedChords)
      () {
        final bytes = unhex(chords[chord.name] ?? '');
        return ChordResult(chord, bytes, decodeRecorded(bytes));
      }(),
  ];
}

/// The recording of [results], replayable with `--bytes`.
String recordingOf(List<ChordResult> results) =>
    const JsonEncoder.withIndent('  ').convert({
      'chords': {for (final r in results) r.chord.name: hex(r.bytes)},
    });

const _newlineKeys = {'Shift+Enter', 'Ctrl+J'};

/// Writes the chord checks into [evidence].
///
/// [windows] selects the newline rule of G2: on Windows terminals one of
/// Shift+Enter and Ctrl+J must arrive as a newline, elsewhere Ctrl+J must.
void checkChords(
  Evidence evidence,
  List<ChordResult> results, {
  required bool windows,
}) {
  final byName = {for (final r in results) r.chord.name: r};
  final chords = <String, Object?>{};
  for (final r in results) {
    final key = r.key;
    final actions = <String, String?>{
      for (final layer in InputLayer.values)
        layer.name: key == null ? null : route(key, layer)?.action.name,
    };
    chords[r.chord.name] = {
      'bytes': hex(r.bytes),
      'event': key == null ? null : identity(key),
      'actions': actions,
    };
    // The newline keys are recorded here and judged by the newline rule
    // below: G2 needs one of them, not each.
    if (_newlineKeys.contains(r.chord.name)) continue;
    evidence.check('${r.chord.name} arrives', pass: key != null);
    final wrong = [
      for (final layer in InputLayer.values)
        if (actions[layer.name] != r.chord.layers[layer]?.name)
          '${layer.name}: ${actions[layer.name]} '
              '(expected ${r.chord.layers[layer]?.name})',
    ];
    evidence.check(
      '${r.chord.name} reaches its action in each layer',
      pass: key != null && wrong.isEmpty,
      detail: wrong.isEmpty ? null : wrong,
    );
    final same = [
      for (final other in results)
        if (other != r &&
            !_newlineKeys.contains(other.chord.name) &&
            key != null &&
            other.key != null &&
            identity(other.key!) == identity(key))
          other.chord.name,
    ];
    evidence.check(
      '${r.chord.name} is distinct',
      pass: key != null && same.isEmpty,
      detail: same.isEmpty ? null : {'same_as': same},
    );
  }
  evidence.data['chords'] = chords;
  evidence.data['enter_bytes'] = hex(byName['Enter']?.bytes ?? const []);
  evidence.data['ctrl_j_bytes'] = hex(byName['Ctrl+J']?.bytes ?? const []);

  bool newline(String name) {
    final r = byName[name];
    final enter = byName['Enter']?.key;
    final key = r?.key;
    return key != null &&
        route(key, InputLayer.composer)?.action == KeyAction.newline &&
        (enter == null || identity(enter) != identity(key));
  }

  final newlineKeys = [
    for (final name in ['Shift+Enter', 'Ctrl+J'])
      if (newline(name)) name,
  ];
  evidence.data['newline_keys'] = newlineKeys;
  evidence.check(
    windows
        ? 'a newline key arrives distinct from Enter'
        : 'Ctrl+J arrives as a distinct newline',
    pass: windows ? newlineKeys.isNotEmpty : newlineKeys.contains('Ctrl+J'),
    detail: {'newline_keys': newlineKeys},
  );
}
