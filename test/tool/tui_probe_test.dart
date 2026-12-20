import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';

import '../../tool/src/tui_probe/evidence.dart' show terminalIdentity;
import '../../tool/src/tui_probe/keys.dart' show hex;
import '../../tool/tui_probe.dart';

const _fixtures = 'test/fixtures/tui';

void main() {
  late Directory dir;

  setUp(() => dir = Directory.systemTemp.createTempSync('tui_probe_test_'));
  tearDown(() => dir.deleteSync(recursive: true));

  Future<(int, Map<String, Object?>)> probe(List<String> args) async {
    final out = '${dir.path}/evidence.json';
    final code = await runProbe([...args, '--out', out]);
    final doc = (jsonDecode(File(out).readAsStringSync()) as Map)
        .cast<String, Object?>();
    return (code, doc);
  }

  Map<String, String> results(Map<String, Object?> doc) => {
    for (final c in (doc['checks'] as List).cast<Map<String, Object?>>())
      c['name'] as String: c['result'] as String,
  };

  Map<String, Object?> recording(String name) => (jsonDecode(
    File('$_fixtures/keys_synthetic_$name.json').readAsStringSync(),
  ) as Map).cast<String, Object?>();

  String write(String name, Object content) {
    final file = File('${dir.path}/$name');
    if (content is List<int>) {
      file.writeAsBytesSync(content);
    } else {
      file.writeAsStringSync(jsonEncode(content));
    }
    return file.path;
  }

  void expectSchema(Map<String, Object?> doc, String probe) {
    expect(doc['schema'], isA<int>());
    expect(doc['probe'], probe);
    expect(doc['source'], 'fixture');
    expect(doc['result'], anyOf('pass', 'fail'));
    final build = doc['build'] as Map;
    expect(build['revision'], matches(RegExp(r'^[0-9a-f]{40}$')));
    expect(build['source_sha256'], matches(RegExp(r'^[0-9a-f]{64}$')));
    expect((doc['pubspec_lock'] as Map)['nocterm'], '0.9.0');
    final exe = doc['executable'] as Map;
    expect(exe['sha256'], matches(RegExp(r'^[0-9a-f]{64}$')));
    expect(doc['renderer'], isA<String>());
    final fixtures = ((doc['workload'] as Map)['fixtures'] as List)
        .cast<Map<String, Object?>>();
    expect(fixtures, isNotEmpty);
    for (final f in fixtures) {
      expect(f['sha256'], matches(RegExp(r'^[0-9a-f]{64}$')));
    }
    expect(doc['hardware'], isA<Map<String, Object?>>());
    expect((doc['os'] as Map)['name'], Platform.operatingSystem);
    expect(doc['terminal'], isA<Map<String, Object?>>());
    expect(doc['window'], containsPair('columns', anything));
    final checks = (doc['checks'] as List).cast<Map<String, Object?>>();
    expect(checks, isNotEmpty);
    for (final c in checks) {
      expect(c['name'], isA<String>());
      expect(c['result'], anyOf('pass', 'fail'));
    }
    expect(
      doc['result'],
      checks.every((c) => c['result'] == 'pass') ? 'pass' : 'fail',
    );
  }

  group('keys', () {
    for (final (name, platform) in [
      ('kitty', 'posix'),
      ('legacy', 'posix'),
      ('win32', 'windows'),
    ]) {
      test('replays the synthetic $name recording and passes', () async {
        final (code, doc) = await probe([
          'keys',
          '--bytes',
          '$_fixtures/keys_synthetic_$name.json',
          '--platform',
          platform,
          '--no-pty',
        ]);
        expectSchema(doc, 'keys');
        expect(results(doc).values, everyElement('pass'));
        expect(code, 0);
        final data = doc['data'] as Map;
        expect((data['recording'] as Map)['synthetic'], isTrue);
        expect(data['enter_bytes'], isNotEmpty);
        expect(data['ctrl_j_bytes'], isNotEmpty);
        expect((data['chords'] as Map).keys, contains('Alt+M'));
      });
    }

    test('the legacy recording qualifies Ctrl+J alone as newline', () async {
      final (_, doc) = await probe([
        'keys',
        '--bytes',
        '$_fixtures/keys_synthetic_legacy.json',
        '--platform',
        'posix',
        '--no-pty',
      ]);
      expect((doc['data'] as Map)['newline_keys'], ['Ctrl+J']);
    });

    test('a Ctrl+J that sends Enter fails the newline check', () async {
      final r = recording('legacy');
      (r['chords'] as Map)['Ctrl+J'] = hex([0x0d]);
      final (code, doc) = await probe([
        'keys',
        '--bytes',
        write('r.json', r),
        '--platform',
        'posix',
        '--no-pty',
      ]);
      expect(results(doc)['Ctrl+J arrives as a distinct newline'], 'fail');
      expect(doc['result'], 'fail');
      expect(code, 1);
    });

    test('on Windows, Shift+Enter alone is enough', () async {
      final r = recording('win32');
      (r['chords'] as Map)['Ctrl+J'] = '';
      final (code, doc) = await probe([
        'keys',
        '--bytes',
        write('r.json', r),
        '--platform',
        'windows',
        '--no-pty',
      ]);
      expect(results(doc)['a newline key arrives distinct from Enter'], 'pass');
      expect((doc['data'] as Map)['newline_keys'], ['Shift+Enter']);
      expect(code, 0);
    });

    test('a missing Alt+M fails', () async {
      final r = recording('kitty');
      (r['chords'] as Map)['Alt+M'] = '';
      final (code, doc) = await probe([
        'keys',
        '--bytes',
        write('r.json', r),
        '--platform',
        'posix',
        '--no-pty',
      ]);
      expect(results(doc)['Alt+M arrives'], 'fail');
      expect(code, 1);
    });

    test('two chords sending the same key fail as not distinct', () async {
      final r = recording('kitty');
      final chords = r['chords'] as Map;
      chords['Ctrl+Up'] = chords['PgUp'];
      final (code, doc) = await probe([
        'keys',
        '--bytes',
        write('r.json', r),
        '--platform',
        'posix',
        '--no-pty',
      ]);
      expect(results(doc)['Ctrl+Up is distinct'], 'fail');
      expect(results(doc)['PgUp is distinct'], 'fail');
      expect(code, 1);
    });
  });

  group('paste', () {
    final fixture = File('$_fixtures/paste_200.txt').readAsBytesSync();
    List<int> pasted(List<int> body) => [
      ...latin1.encode('\x1b[200~'),
      ...body,
      ...latin1.encode('\x1b[201~'),
    ];

    test('the 200-line fixture has 200 lines', () {
      final text = utf8.decode(fixture);
      expect(text, endsWith('\n'));
      expect('\n'.allMatches(text), hasLength(200));
      expect(text, isNot(contains('\r')));
    });

    test('replays the synthetic recording and passes', () async {
      final (code, doc) = await probe([
        'paste',
        '--bytes',
        '$_fixtures/paste_200_synthetic.bin',
      ]);
      expectSchema(doc, 'paste');
      expect(results(doc).values, everyElement('pass'));
      expect(code, 0);
      expect((doc['workload'] as Map)['fixtures'], hasLength(2));
    });

    test('CR LF line endings pass too', () async {
      final body = utf8.encode(utf8.decode(fixture).replaceAll('\n', '\r\n'));
      final (code, _) = await probe([
        'paste',
        '--bytes',
        write('p.bin', pasted(body)),
      ]);
      expect(code, 0);
    });

    test(
      'a conhost paste carried in win32-input-mode records passes',
      () async {
        // conhost sends every pasted character, the markers included, as a
        // key record; characters off the keyboard layout arrive on an Alt
        // release.
        String record(int vk, int uc, int down, int cs) =>
            '\x1b[$vk;0;$uc;$down;$cs;1_';
        final records = StringBuffer();
        final text =
            '\x1b[200~${utf8.decode(fixture).replaceAll('\n', '\r')}'
            '\x1b[201~';
        for (final unit in text.codeUnits) {
          if (unit > 0x2000) {
            records
              ..write(record(0x12, 0, 1, 2))
              ..write(record(0x12, unit, 0, 0));
          } else {
            records
              ..write(record(0, unit, 1, 0))
              ..write(record(0, unit, 0, 0));
          }
        }
        final (code, doc) = await probe([
          'paste',
          '--bytes',
          write('p.bin', latin1.encode(records.toString())),
        ]);
        expect(results(doc).values, everyElement('pass'));
        expect(code, 0);
      },
    );

    test('a paste without markers fails', () async {
      // Terminals send a pasted newline as CR, which is Enter unmarked.
      final body = [for (final b in fixture) b == 0x0a ? 0x0d : b];
      final (code, doc) = await probe([
        'paste',
        '--bytes',
        write('p.bin', body),
      ]);
      expect(results(doc)['delimited by bracketed paste markers'], 'fail');
      expect(results(doc)['exactly one paste event'], 'fail');
      expect(results(doc)['no submit'], 'fail');
      expect(code, 1);
    });

    test('a paste split in two fails', () async {
      final half = fixture.length ~/ 2;
      final (code, doc) = await probe([
        'paste',
        '--bytes',
        write('p.bin', [
          ...pasted(fixture.sublist(0, half)),
          ...pasted(fixture.sublist(half)),
        ]),
      ]);
      expect(results(doc)['exactly one paste event'], 'fail');
      expect(code, 1);
    });

    test('a changed byte fails the text check', () async {
      final changed = [...fixture]..[30] = 0x21;
      final (code, doc) = await probe([
        'paste',
        '--bytes',
        write('p.bin', pasted(changed)),
      ]);
      final text = (doc['checks'] as List)
          .cast<Map<String, Object?>>()
          .firstWhere(
            (c) =>
                c['name'] ==
                'text equals the fixture after CR LF and CR become LF',
          );
      expect(text['result'], 'fail');
      expect((text['detail'] as Map)['first_difference'], 30);
      expect(code, 1);
    });

    test('an Enter after the paste fails no submit', () async {
      final (code, doc) = await probe([
        'paste',
        '--bytes',
        write('p.bin', [...pasted(fixture), 0x0d]),
      ]);
      expect(results(doc)['no submit'], 'fail');
      expect(code, 1);
    });
  });

  test('GNOME Terminal started from Windows is not taken for Windows '
      'Terminal', () {
    // Windows Terminal passes WT_SESSION into WSL, and a GNOME Terminal
    // started from there inherits it; VTE sets VTE_VERSION itself.
    final id = terminalIdentity({
      'WT_SESSION': 'x',
      'VTE_VERSION': '7600',
      'GNOME_TERMINAL_SCREEN': '/org/gnome/Terminal/screen/1',
      'TERM': 'xterm-256color',
      'WSL_DISTRO_NAME': 'Ubuntu',
    });
    expect(id['name'], 'GNOME Terminal');
    expect(id['version'], '7600');
    expect(id['markers'], [
      'GNOME_TERMINAL_SCREEN',
      'VTE_VERSION',
      'WT_SESSION',
    ]);
    expect(terminalIdentity({'WT_SESSION': 'x'})['name'], 'Windows Terminal');
  });

  test('a usage error exits 64', () async {
    expect(await runProbe(['nope']), 64);
    expect(await runProbe([]), 64);
    expect(await runProbe(['keys', 'extra']), 64);
  });
}
