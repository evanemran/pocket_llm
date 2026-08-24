import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_llm/services/voice/native_speech_service.dart';

void main() {
  test('holds tokens back until a sentence boundary arrives', () {
    final chunker = SentenceChunker();

    expect(chunker.add('The sky '), isNull);
    expect(chunker.add('looks blue'), isNull);
    expect(chunker.add(' because of scattering.'), isNotNull);
  });

  test('emits the completed sentence and keeps the remainder', () {
    final chunker = SentenceChunker();

    chunker.add('Water boils at 100 degrees.');
    final second = chunker.add(' Ice melts at zero degrees.');

    expect(second, 'Ice melts at zero degrees.');
  });

  test('does not emit fragments too short to be a sentence', () {
    final chunker = SentenceChunker();

    // An abbreviation should not be spoken on its own.
    expect(chunker.add('e.g.'), isNull);
    expect(chunker.add(' a longer clause follows here.'), isNotNull);
  });

  test('flush returns trailing text that never got punctuation', () {
    final chunker = SentenceChunker();
    chunker.add('An unfinished thought');

    expect(chunker.flush(), 'An unfinished thought');
    expect(chunker.flush(), isNull);
  });

  test('splits on newlines as well as terminal punctuation', () {
    final chunker = SentenceChunker();

    expect(chunker.add('First line of the answer\n'), isNotNull);
  });

  test('clear discards buffered text', () {
    final chunker = SentenceChunker();
    chunker.add('Partial text');
    chunker.clear();

    expect(chunker.flush(), isNull);
  });
}
