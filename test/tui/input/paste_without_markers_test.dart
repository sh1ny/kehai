import 'package:kehai/src/tui/input/events.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  group('Paste without markers', () {
    test('Terminal without paste markers', () {
      expect(decode(['a\rb']), [ch('a'), key(Key.enter), ch('b')]);
    });
  });
}
