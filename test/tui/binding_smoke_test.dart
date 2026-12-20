import 'package:nocterm/nocterm.dart';
import 'package:test/test.dart';

/// A5: nocterm's exported test binding renders a component to an inspectable
/// text buffer without a terminal (design D18, task 1.3).
void main() {
  test('test binding renders a component to a text buffer', () async {
    final tester = await NoctermTester.create(size: const Size(20, 3));
    await tester.pumpComponent(const Text('kehai'));
    final state = tester.terminalState;
    expect(state.getTextAt(0, 0, length: 5), 'kehai');
    expect(state.containsText('kehai'), isTrue);
    expect(tester.frameCount, greaterThan(0));
  });
}
