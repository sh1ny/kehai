import 'package:kehai/src/tui/input/decoder.dart';
import 'package:kehai/src/tui/input/events.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  group('Paste arrives as one event', () {
    test('Bracketed multi-line paste', () {
      final out = decode(['$esc[200~', 'a\r\n\r\nb\tc', '$esc[201~']);
      expect(out, [const PasteEvent('a\n\nb\tc')]);
    });

    test('Paste end marker split across reads', () {
      for (var cut = 1; cut < 6; cut++) {
        final marker = '$esc[201~';
        final d = decoderWith(['$esc[200~hello']);
        expect(d.add(t(marker.substring(0, cut))), isEmpty, reason: 'cut $cut');
        expect(d.add(t(marker.substring(cut))), [const PasteEvent('hello')]);
      }
    });

    test('Paste spread over many reads', () {
      final lines = [for (var i = 0; i < 3000; i++) 'line $i\tvalue'];
      // Windows records: one character per record, 512 per read, with a
      // read ending right after a CR.
      final stream = '$esc[200~${lines.join('\r\n')}$esc[201~';
      final reads = <String>[];
      var at = 0;
      final firstCr = stream.indexOf('\r');
      reads.add(stream.substring(0, firstCr + 1));
      at = firstCr + 1;
      while (at < stream.length) {
        final end = at + 512 < stream.length ? at + 512 : stream.length;
        reads.add(stream.substring(at, end));
        at = end;
      }
      final out = decode(reads);
      expect(out, [PasteEvent(lines.join('\n'))]);
    });

    test('Paste carried in win32-input-mode key sequences', () {
      final out = decode([
        w32Text('$esc[200~a\r\nb$esc[201~'),
        w32(0x41, 0x61, sc: 30),
      ]);
      expect(out, [const PasteEvent('a\nb'), ch('a')]);
    });

    test('conhost paste with characters composed through Alt', () {
      // Recorded on conhost: an em dash, an emoji and a check mark that are
      // not on the keyboard layout each arrive on an Alt release.
      final out = decode([
        w32Text('$esc[200~a '),
        w32AltComposed(0x2014),
        w32AltComposed(0xd83d),
        w32AltComposed(0xde00),
        w32AltComposed(0x2713),
        w32Text('\r\nb$esc[201~'),
      ]);
      expect(out, [const PasteEvent('a \u2014\u{1f600}\u2713\nb')]);
    });

    test('Same input, any read boundaries', () {
      final stream = b('ab$esc[200~x\r\ny\rz$esc[201~c\r');
      final whole = InputDecoder().add(BytesToken.of(stream));
      expect(whole, [
        ch('a'),
        ch('b'),
        const PasteEvent('x\ny\nz'),
        ch('c'),
        key(Key.enter),
      ]);
      for (var cut = 1; cut < stream.length; cut++) {
        final d = InputDecoder();
        final split = [
          ...d.add(BytesToken.of(stream.sublist(0, cut))),
          ...d.add(BytesToken.of(stream.sublist(cut))),
        ];
        expect(split, whole, reason: 'cut at $cut');
      }
    });

    test('No clipboard write on paste', () {
      // The decoder has no output path at all: decoding a paste yields
      // only the paste event. The client's write path is checked by the
      // client tests and by the G1 probe check (no OSC 52 in output bytes).
      final out = decode(['$esc[200~copy me$esc[201~']);
      expect(out, [const PasteEvent('copy me')]);
    });
  });
}
