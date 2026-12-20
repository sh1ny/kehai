import 'package:kehai/kehai.dart';
import 'package:test/test.dart';

import '../support/answerer_support.dart';
import '../support/grant_rpc_support.dart';
import '../support/rpc_support.dart';

void main() {
  test('Free-text answer that reads like a grant', () async {
    final g = await GrantRig.start([
      [
        modelCall('q1', 'ask', '{"question":"how?","allow_text":true}'),
        toolUse,
      ],
      textStep(['thanks']),
    ]);
    g.submit();
    final item = await g.prompt();
    final reply = await g.answer(item, 'allow-session');
    expect(reply['type'], 'reply');
    await g.settled();

    final outputs = g.rig.provider.requests.last.items
        .whereType<ToolOutputItem>()
        .map((o) => o.output);
    expect(outputs.single, contains('allow-session'));
    expect(g.grants.installed, isEmpty);
    expect(g.grants.reserved, 0);
  });

  test('Relayed question choice named like a grant', () async {
    final relayed = relayedPrompt('implementer', 'j-1', {
      'key': 'c-1',
      'kind': 'question',
      'tool': 'ask',
      'input': {'question': 'next?'},
      'choices': ['allow-session', 'stop'],
      'allow_text': false,
    })!;
    final answerer = RecordingAnswerer();
    final channel = PromptChannel(answerer);
    final grants = SessionGrants();
    final answer = channel.open(
      relayed.item,
      CancelToken(),
      choices: relayed.choices,
      acceptText: relayed.acceptText,
    );
    final item = await answerer.item(0);
    expect(item.choices, ['allow-session', 'stop']);
    expect(channel.reply(item.key, 'allow-session'), isNull);

    expect(await answer, 'allow-session');
    expect(grants.installed, isEmpty);
  });

  test('Path grant without a word count', () async {
    final g = await GrantRig.start([
      [modelCall('w1', 'write', '{"path":"a.txt","content":"x"}'), toolUse],
      textStep(['done']),
    ]);
    g.submit();
    final item = await g.prompt();
    expect(item['choices'], ['allow', 'allow-session', 'deny']);

    final reply = await g.answer(item, 'allow-session');
    expect(reply['type'], 'reply');
    await g.settled();

    expect(g.file.runs, 1);
    expect(g.grants.installed.single, isA<PathGrant>());
  });
}
