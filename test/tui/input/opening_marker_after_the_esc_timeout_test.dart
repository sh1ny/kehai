import 'package:kehai/src/tui/input/events.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  group('Opening marker after the Esc timeout', () {
    test('Late marker with a Return in the paste', () {
      final out = decode([
        const EscTimeoutToken(),
        t('[200~ls\r', ms: 80),
        t('$esc[201~', ms: 90),
      ]);
      expect(out, [
        key(Key.escape),
        ...typed('[200~ls', ms: 80),
        key(Key.enter, ms: 80),
      ]);
      expect(out.whereType<PasteEvent>(), isEmpty);
    });
  });
}
