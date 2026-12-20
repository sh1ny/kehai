/// `paste`: one paste of the fixture through the production decoder and
/// router, compared with the fixture (gate G1).
library;

import 'dart:async';
import 'dart:convert';

import 'package:kehai/src/tui/input/events.dart';
import 'package:kehai/src/tui/keys/key_map.dart';

import 'evidence.dart';
import 'live_input.dart';

/// The paste fixture, relative to the package root.
const pasteFixture = 'test/fixtures/tui/paste_200.txt';

/// Normalises line endings as the decoder does: CR LF and CR become LF.
String normaliseNewlines(String text) =>
    text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');

/// Collects events from the live terminal until [quiet] passes with no
/// input after the first paste, or [wait] passes with none at all.
Future<(List<InputEvent>, List<int>)> collectLivePaste(
  LiveInput input, {
  Duration wait = const Duration(seconds: 60),
  Duration quiet = const Duration(seconds: 2),
}) async {
  input.output.write('\r\x1b[2Kpaste the whole of $pasteFixture now');
  final events = <InputEvent>[];
  final done = Completer<void>();
  Timer? timer = Timer(wait, done.complete);
  final sub = input.events.listen((e) {
    if (e.event is FocusEvent) return;
    events.add(e.event);
    if (events.any((x) => x is PasteEvent)) {
      timer?.cancel();
      timer = Timer(quiet, () {
        if (!done.isCompleted) done.complete();
      });
    }
  });
  await done.future;
  timer?.cancel();
  await sub.cancel();
  input.output.write('\r\x1b[2K');
  return (events, input.raw.toBytes());
}

/// Writes the paste checks into [evidence].
void checkPaste(
  Evidence evidence, {
  required List<int> fixture,
  required List<InputEvent> events,
  required List<int> rawBytes,
  required bool wroteOsc52,
}) {
  final expected = normaliseNewlines(utf8.decode(fixture));
  final pastes = events.whereType<PasteEvent>().toList();
  final raw = latin1.decode(rawBytes);
  // In win32-input-mode each marker character comes as a key record of
  // its own, so the markers are looked for in the characters the records
  // carry as well as in the plain bytes.
  final carried = win32Characters(raw);
  bool marked(String s) => s.contains('\x1b[200~') && s.contains('\x1b[201~');
  evidence.check(
    'delimited by bracketed paste markers',
    pass: marked(raw) || marked(carried),
  );
  evidence.check(
    'exactly one paste event',
    pass: pastes.length == 1,
    detail: {'paste_events': pastes.length},
  );
  final text = pastes.length == 1 ? pastes.single.text : null;
  int? firstDifference;
  if (text != null && text != expected) {
    final n = text.length < expected.length ? text.length : expected.length;
    firstDifference = n;
    for (var i = 0; i < n; i++) {
      if (text.codeUnitAt(i) != expected.codeUnitAt(i)) {
        firstDifference = i;
        break;
      }
    }
  }
  evidence.check(
    'text equals the fixture after CR LF and CR become LF',
    pass: text == expected,
    detail: text == expected
        ? null
        : {
            'expected_length': expected.length,
            'actual_length': text?.length,
            'first_difference': firstDifference,
          },
  );
  final submits = [
    for (final e in events)
      if (route(e, InputLayer.composer)?.action == KeyAction.submit) '$e',
  ];
  evidence.check(
    'no submit',
    pass: submits.isEmpty,
    detail: submits.isEmpty ? null : submits,
  );
  evidence.check('no OSC 52 in the output bytes', pass: !wroteOsc52);
  evidence.data['events'] = [
    for (final e in events)
      e is PasteEvent ? 'PasteEvent(${e.text.length} chars)' : '$e',
  ];
}

final _win32Record = RegExp(r'\x1b\[(\d*);(\d*);(\d*);(\d*);(\d*);(\d*)_');

/// The characters carried by the win32-input-mode key records in [raw]:
/// each key press's character, and a character delivered on the release
/// of Alt (virtual key 0x12).
String win32Characters(String raw) {
  final units = <int>[];
  for (final m in _win32Record.allMatches(raw)) {
    final vk = int.tryParse(m[1]!) ?? 0;
    final uc = int.tryParse(m[3]!) ?? 0;
    final down = (int.tryParse(m[4]!) ?? 0) != 0;
    if (uc != 0 && (down || vk == 0x12)) units.add(uc);
  }
  return String.fromCharCodes(units);
}
