/// A copy of one whole text, such as an undelivered steer.
library;

import '../safe_text.dart';
import 'copier.dart';
import 'selection_copy.dart';

/// Copies [text] whole, escaped as multi-line text is drawn.
final class TextCopy implements CopyPayload {
  TextCopy(this.text);

  final String text;

  int _limit = 4 << 20;

  @override
  void begin(int limitBytes) => _limit = limitBytes;

  @override
  bool get changed => false;

  @override
  PayloadResult step() {
    final out = ClipboardText()..add(text, 0, text.length, SafeKind.multiLine);
    if (out.bytes > _limit) return PayloadRefused(CopyNotices.tooLarge(_limit));
    return out.result();
  }
}
