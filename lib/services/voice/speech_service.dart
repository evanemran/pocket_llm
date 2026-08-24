/// Voice abstraction so the UI never depends on a specific engine.
///
/// The shipped implementation uses Android's built-in speech engines
/// (`speech_to_text` + `flutter_tts`). A fully-offline implementation backed by
/// `flutter_gemma_speech` can replace it without touching the UI.
library;

class SpeechUnavailable implements Exception {
  const SpeechUnavailable(this.message);
  final String message;

  @override
  String toString() => message;
}

/// A partial or final transcription.
class Transcript {
  const Transcript(this.text, {required this.isFinal});
  final String text;
  final bool isFinal;
}

abstract interface class SpeechRecognizer {
  /// True once the platform reports a usable recognizer and permission is held.
  bool get isAvailable;

  bool get isListening;

  Future<bool> initialize();

  /// Emits partial transcripts as the user speaks, ending with a final one.
  Stream<Transcript> listen();

  Future<void> stop();

  Future<void> cancel();

  Future<void> dispose();
}

abstract interface class SpeechSynthesizer {
  bool get isSpeaking;

  Future<void> initialize();

  /// Queues [text]. Call repeatedly to stream a reply sentence by sentence.
  Future<void> speak(String text);

  Future<void> stop();

  Future<void> setRate(double rate);

  Future<void> dispose();
}
