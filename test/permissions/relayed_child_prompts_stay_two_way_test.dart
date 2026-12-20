import 'package:kehai/kehai.dart';
import 'package:test/test.dart';

import '../support/answerer_support.dart';

void main() {
  test('Relayed prompt', () async {
    final child = {
      'key': 'c-1',
      'kind': 'permission',
      'tool': 'bash',
      'input': {'command': 'dart test a.dart'},
      'choices': ['allow', 'allow-session', 'deny'],
      'grant': {
        'kind': 'prefix',
        'argv': ['dart', 'test', 'a.dart'],
        'proposed': 2,
      },
    };
    final relayed = relayedPrompt('implementer', 'j-1', child)!;
    final answerer = RecordingAnswerer();
    final channel = PromptChannel(answerer);
    final answer = channel.open(
      relayed.item,
      CancelToken(),
      choices: relayed.choices,
      acceptText: relayed.acceptText,
    );
    final item = await answerer.item(0);

    expect(item.toJson()['choices'], ['allow', 'deny']);
    expect(item.grant, isNull);
    expect(
      channel.reply(item.key, 'allow-session'),
      'answer must be one of: allow, deny',
    );
    expect(channel.reply(item.key, 'allow'), isNull);
    expect(await answer, 'allow');
  });
}
