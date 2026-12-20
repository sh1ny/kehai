import 'package:kehai/src/tui/input/events.dart';
import 'package:kehai/src/tui/keys/key_map.dart';
import 'package:test/test.dart';

/// Each qualified chord as the decoder reports it.
const _events = <String, KeyEvent>{
  'Enter': KeyEvent(Key.enter),
  'Shift+Enter': KeyEvent(Key.enter, shift: true),
  'Ctrl+J': KeyEvent(Key.char, char: 'j', ctrl: true),
  'Alt+M': KeyEvent(Key.char, char: 'm', alt: true),
  'Alt+U': KeyEvent(Key.char, char: 'u', alt: true),
  'Alt+E': KeyEvent(Key.char, char: 'e', alt: true),
  'Alt+Up': KeyEvent(Key.up, alt: true),
  'Alt+/': KeyEvent(Key.char, char: '/', alt: true),
  'Alt+L': KeyEvent(Key.char, char: 'l', alt: true),
  'Esc': KeyEvent(Key.escape),
  'Ctrl+C': KeyEvent(Key.char, char: 'c', ctrl: true),
  'Ctrl+O': KeyEvent(Key.char, char: 'o', ctrl: true),
  'Ctrl+D': KeyEvent(Key.char, char: 'd', ctrl: true),
  'PgUp': KeyEvent(Key.pageUp),
  'PgDn': KeyEvent(Key.pageDown),
  'Ctrl+Up': KeyEvent(Key.up, ctrl: true),
  'Ctrl+Down': KeyEvent(Key.down, ctrl: true),
  'Ctrl+Home': KeyEvent(Key.home, ctrl: true),
  'Ctrl+End': KeyEvent(Key.end, ctrl: true),
};

void main() {
  test('every qualified chord has its decoded form here', () {
    expect(_events.keys, [for (final c in qualifiedChords) c.name]);
  });

  for (final chord in qualifiedChords) {
    test('${chord.name} reaches its action in each layer, '
        'and nothing where it is unbound', () {
      final event = _events[chord.name]!;
      for (final layer in InputLayer.values) {
        expect(
          route(event, layer)?.action,
          chord.layers[layer],
          reason: layer.name,
        );
      }
    });
  }

  test('Ctrl+G is unbound in every layer', () {
    const ctrlG = KeyEvent(Key.char, char: 'g', ctrl: true);
    for (final layer in InputLayer.values) {
      expect(route(ctrlG, layer), isNull, reason: layer.name);
    }
  });

  test('the too-small layer answers only Ctrl+C and resize', () {
    expect(
      route(const KeyEvent(Key.char, char: 'x'), InputLayer.tooSmall),
      isNull,
    );
    expect(
      route(const ResizeEvent(80, 24), InputLayer.tooSmall)?.action,
      KeyAction.resize,
    );
  });

  test('a paste inserts in the composer and is ignored by a prompt', () {
    const paste = PasteEvent('a\nb');
    expect(
      route(paste, InputLayer.composer),
      const RoutedAction(KeyAction.paste, text: 'a\nb'),
    );
    expect(route(paste, InputLayer.prompt), isNull);
  });

  test('a prompt takes digits 1 to 9 as a numbered choice', () {
    expect(
      route(const KeyEvent(Key.char, char: '3'), InputLayer.prompt),
      const RoutedAction(KeyAction.chooseNumber, number: 3),
    );
    expect(
      route(const KeyEvent(Key.char, char: '0'), InputLayer.prompt),
      isNull,
    );
  });
}
