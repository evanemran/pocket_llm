import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_llm/services/think_tag_cleaner.dart';

void main() {
  test('removes complete think blocks', () {
    expect(
      ThinkTagCleaner.finalize(
        '<think>plan the answer</think>\nFlutter is a UI toolkit.',
      ),
      'Flutter is a UI toolkit.',
    );
  });

  test('removes orphan closing tags like the ones leaking into chat', () {
    expect(
      ThinkTagCleaner.finalize(
        '</think>\n</think>\nCertainly! Let me know if you need more.',
      ),
      'Certainly! Let me know if you need more.',
    );
  });

  test('hides partial trailing tags while streaming', () {
    expect(
      ThinkTagCleaner.clean('Hello </th', streaming: true),
      'Hello ',
    );
    expect(
      ThinkTagCleaner.clean('Hello </think> world', streaming: true),
      'Hello  world',
    );
  });
}
