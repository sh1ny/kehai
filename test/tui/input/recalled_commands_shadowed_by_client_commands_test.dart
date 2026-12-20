// terminal-input → Recalled commands shadowed by client commands.
import 'package:kehai/src/tui/model/client_model.dart';
import 'package:test/test.dart';

import 'composer_support.dart';

const _quitNotice =
    '/quit is a client command here; the workspace command quit cannot run '
    'from this client';

/// A resumed session whose one exchange ran workspace command [name].
ClientModel _resumed(String name, String args) {
  final tree = TreeBuilder()
    ..exchange(
      'x-00000001',
      'r1',
      prompt: 'expanded $name body',
      command: {'name': name, 'args': args, 'source': 'user', 'sha256': '0'},
    );
  return newModel()..applyEvent(tree.snapshot());
}

void main() {
  test('Recalled workspace quit', () {
    final model = _resumed('quit', '');
    model.handle(up);
    expect(model.draft.text, '/quit');

    final effects = model.handle(enter);

    expect(effects, isEmpty);
    expect(model.draft.text, '/quit');
    expect(model.notice, _quitNotice);

    // Alt+M is refused the same way.
    expect(model.handle(altM), isEmpty);
    expect(model.notice, _quitNotice);
  });

  test('Cleared and restored workspace quit', () {
    final model = _resumed('quit', '');
    feed(model, [up, ctrlC]);
    expect(model.draft.isEmpty, isTrue);
    expect(model.clearedDraft, '/quit');
    feed(model, [up]);
    expect(model.draft.text, '/quit');

    final effects = model.handle(enter);

    expect(effects, isEmpty);
    expect(model.draft.text, '/quit');
    expect(model.notice, _quitNotice);
  });

  test('Help in a fresh session', () {
    final model = newModel()..applyEvent(emptySnapshot());
    feed(model, [...typed('/help'), enter]);

    final overlay = model.overlay;
    expect(overlay, isA<HelpOverlay>());
    final help = (overlay! as HelpOverlay).lines.join('\n');
    for (final name in [
      'sense',
      'context',
      'model',
      'effort',
      'help',
      'quit',
    ]) {
      expect(help, contains('/$name'));
    }
    expect(
      help,
      contains(
        'a workspace command with one of them cannot run from this client',
      ),
    );
    // The client has no list of installed workspace commands to show.
    expect(help, isNot(contains('workspace commands:')));
    expect(model.draft.isEmpty, isTrue);
  });

  test('Recalled workspace effort', () {
    final model = _resumed('effort', 'high');
    model.handle(up);
    expect(model.draft.text, '/effort high');

    expect(model.handle(enter), isEmpty);
    expect(model.overlay, isNull);
    expect(
      model.notice,
      '/effort is a client command here; the workspace command effort cannot '
      'run from this client',
    );

    // After an edit, Enter follows the ordinary rules: the client command.
    feed(model, [backspace, ...typed('h'), enter]);
    expect(model.overlay, isA<CommandOverlay>());
    expect((model.overlay! as CommandOverlay).name, 'effort');
    expect(model.draft.isEmpty, isTrue);
  });
}
