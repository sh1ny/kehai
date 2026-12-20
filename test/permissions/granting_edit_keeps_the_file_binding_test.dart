import 'dart:io';

import 'package:kehai/kehai.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/grant_support.dart';

void main() {
  test("Undisplayed line changed after a granting edit's approval", () async {
    late File file;
    final h = await GrantHarness.create(
      realFileTools: true,
      seams: ToolRuntimeSeams(
        beforeRunning: (key) async {
          final lines = file.readAsLinesSync();
          lines[39] = 'changed by another process';
          file.writeAsStringSync('${lines.join('\n')}\n');
        },
      ),
    );
    file = File(p.join(h.workspace.path, 'lib', 'a.txt'))
      ..writeAsStringSync(
        '${[for (var i = 1; i <= 50; i++) 'line $i'].join('\n')}\n',
      );

    final done = h.call('e1', 'edit', {
      'path': 'lib/a.txt',
      'anchors': <String>[],
      'ops': [
        {'op': 'replace', 'start': 3, 'end': 4, 'text': 'x'},
      ],
    });
    final item = await h.nextPrompt();
    expect(item.input['old'], [
      ['line 3', 'line 4'],
    ]);
    expect(h.answer(item, 'allow-session'), isNull);
    final out = await done;

    expect(h.permission('e1')['scope'], 'session');
    expect(h.permission('e1')['sha256'], isA<String>());
    expect(h.node('e1')['envelope'], 'denied');
    expect(out, contains('the file changed after it was approved; ask again'));
    expect(file.readAsLinesSync()[39], 'changed by another process');
    expect(file.readAsLinesSync()[2], 'line 3');
  });
}
