import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_llm/services/think_tag_cleaner.dart';

void main() {
  test('removes complete think blocks', () {
    expect(
      ModelOutputCleaner.finalize(
        '<think>plan the answer</think>\nFlutter is a UI toolkit.',
      ),
      'Flutter is a UI toolkit.',
    );
  });

  test('removes orphan closing tags like the ones leaking into chat', () {
    expect(
      ModelOutputCleaner.finalize(
        '</think>\n</think>\nCertainly! Let me know if you need more.',
      ),
      'Certainly! Let me know if you need more.',
    );
  });

  test('truncates at <|endoftext|> so past-EOS filler is dropped', () {
    expect(
      ModelOutputCleaner.finalize(
        '<|endoftext|>Since the user asked for a response in a different '
        'format, I\'ll provide the response as requested.\n\n'
        'Sure! Let me know how I can assist you.',
      ),
      '',
    );
    expect(
      ModelOutputCleaner.finalize(
        'Docker is a container platform.<|endoftext|>ignore me',
      ),
      'Docker is a container platform.',
    );
  });

  test('detects and trims runaway zero loops', () {
    final looping = 'Why are there only 1000${'0' * 80}';
    expect(ModelOutputCleaner.isRunawayRepetition(looping), isTrue);
    expect(
      ModelOutputCleaner.finalize(looping),
      'Why are there only 1000',
    );
    expect(
      ModelOutputCleaner.isUnusableAssistantReply(
        '<|endoftext|>Why are there only 1000${'0' * 80}',
      ),
      isTrue,
    );
  });

  test('flags short filler assistants as unusable for replay', () {
    expect(
      ModelOutputCleaner.isUnusableAssistantReply(
        "Certainly! Let me know if you'd like a response in another way. "
        "I'm here to help!",
      ),
      isTrue,
    );
  });

  test('hides partial trailing tags while streaming', () {
    expect(
      ModelOutputCleaner.clean('Hello </th', streaming: true),
      'Hello ',
    );
    expect(
      ModelOutputCleaner.clean('Hello <|endo', streaming: true),
      'Hello ',
    );
  });
}
