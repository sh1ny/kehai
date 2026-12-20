import 'package:test/test.dart';

import '../support/grant_rpc_support.dart';
import '../support/rpc_support.dart';

void main() {
  test('Question with choices and free text', () async {
    final g = await GrantRig.start([
      [
        modelCall(
          'q1',
          'ask',
          '{"question":"branch?","choices":["main","dev"],"allow_text":true}',
        ),
        toolUse,
      ],
      textStep(['thanks']),
    ]);
    g.submit();
    final item = await g.prompt();

    expect(item['kind'], 'question');
    expect(item['choices'], ['main', 'dev']);
    expect(item['allow_text'], isTrue);
    expect((await g.answer(item, 'release'))['type'], 'reply');
    await g.settled();
  });
}
