import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

import 'speech_service.dart';

/// Speech-to-text via Android's on-device recognizer.
///
/// `speech_to_text` requests `RECORD_AUDIO` itself during [initialize], so no
/// separate permission plugin is involved.
class NativeSpeechRecognizer implements SpeechRecognizer {
  NativeSpeechRecognizer();

  final stt.SpeechToText _speech = stt.SpeechToText();
  bool _initialized = false;
  bool _available = false;
  StreamController<Transcript>? _controller;

  @override
  bool get isAvailable => _available;

  @override
  bool get isListening => _speech.isListening;

  @override
  Future<bool> initialize() async {
    if (_initialized) return _available;

    try {
      // Prompts for the microphone permission and returns false if it is
      // denied or the device has no recognition service.
      _available = await _speech.initialize(
        onError: (e) => debugPrint('SpeechRecognizer error: ${e.errorMsg}'),
        onStatus: (s) => debugPrint('SpeechRecognizer status: $s'),
      );
    } catch (e) {
      debugPrint('SpeechRecognizer initialize failed: $e');
      _available = false;
    }
    _initialized = true;
    return _available;
  }

  @override
  Stream<Transcript> listen() {
    final existing = _controller;
    if (existing != null && !existing.isClosed) {
      return Stream.error(
        const SpeechUnavailable('Already listening.'),
      );
    }

    final controller = StreamController<Transcript>();
    _controller = controller;

    Future<void> start() async {
      if (!await initialize()) {
        controller.addError(
          const SpeechUnavailable(
            'Microphone access or speech recognition is unavailable on this '
            'device.',
          ),
        );
        await controller.close();
        return;
      }

      try {
        await _speech.listen(
          onResult: (result) {
            if (controller.isClosed) return;
            controller.add(
              Transcript(
                result.recognizedWords,
                isFinal: result.finalResult,
              ),
            );
            if (result.finalResult) controller.close();
          },
          listenOptions: stt.SpeechListenOptions(
            listenMode: stt.ListenMode.dictation,
            partialResults: true,
            // Prefer the on-device recognizer so dictation keeps working with
            // no network; Android falls back on its own when unsupported.
            onDevice: true,
            cancelOnError: true,
            pauseFor: const Duration(seconds: 3),
            listenFor: const Duration(minutes: 2),
          ),
        );
      } catch (e) {
        if (!controller.isClosed) {
          controller.addError(SpeechUnavailable('Could not start listening: $e'));
          await controller.close();
        }
      }
    }

    controller.onCancel = () async {
      await _speech.cancel();
      _controller = null;
    };

    start();
    return controller.stream;
  }

  @override
  Future<void> stop() async {
    await _speech.stop();
    final c = _controller;
    _controller = null;
    if (c != null && !c.isClosed) await c.close();
  }

  @override
  Future<void> cancel() async {
    await _speech.cancel();
    final c = _controller;
    _controller = null;
    if (c != null && !c.isClosed) await c.close();
  }

  @override
  Future<void> dispose() => cancel();
}

/// Text-to-speech via the device's TTS engine.
///
/// [speak] queues text so a streaming reply can be spoken sentence by sentence
/// while the model is still generating.
class NativeSpeechSynthesizer implements SpeechSynthesizer {
  NativeSpeechSynthesizer();

  final FlutterTts _tts = FlutterTts();
  bool _initialized = false;
  bool _speaking = false;

  @override
  bool get isSpeaking => _speaking;

  @override
  Future<void> initialize() async {
    if (_initialized) return;
    try {
      await _tts.awaitSpeakCompletion(true);
      await _tts.setQueueMode(1); // Queue utterances instead of replacing.
      _tts.setStartHandler(() => _speaking = true);
      _tts.setCompletionHandler(() => _speaking = false);
      _tts.setCancelHandler(() => _speaking = false);
      _tts.setErrorHandler((msg) {
        _speaking = false;
        debugPrint('SpeechSynthesizer error: $msg');
      });
    } catch (e) {
      debugPrint('SpeechSynthesizer initialize failed: $e');
    }
    _initialized = true;
  }

  @override
  Future<void> speak(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    await initialize();
    try {
      _speaking = true;
      await _tts.speak(trimmed);
    } catch (e) {
      _speaking = false;
      debugPrint('SpeechSynthesizer speak failed: $e');
    }
  }

  @override
  Future<void> stop() async {
    try {
      await _tts.stop();
    } catch (e) {
      debugPrint('SpeechSynthesizer stop failed: $e');
    }
    _speaking = false;
  }

  @override
  Future<void> setRate(double rate) async {
    await initialize();
    try {
      await _tts.setSpeechRate(rate.clamp(0.1, 1.0));
    } catch (e) {
      debugPrint('SpeechSynthesizer setRate failed: $e');
    }
  }

  @override
  Future<void> dispose() => stop();
}

/// Splits a token stream into speakable chunks at sentence boundaries so
/// playback can start before generation finishes.
class SentenceChunker {
  final StringBuffer _buffer = StringBuffer();

  static final RegExp _boundary = RegExp(r'[.!?。！？\n]');

  /// Feeds a token and returns a complete sentence when one is ready.
  String? add(String token) {
    _buffer.write(token);
    final text = _buffer.toString();
    final match = _boundary.allMatches(text).lastOrNull;
    if (match == null) return null;

    final end = match.end;
    final sentence = text.substring(0, end).trim();
    // Hold very short fragments back so abbreviations don't get spoken alone.
    if (sentence.length < 12) return null;

    _buffer
      ..clear()
      ..write(text.substring(end));
    return sentence.isEmpty ? null : sentence;
  }

  /// Whatever is left once generation ends.
  String? flush() {
    final rest = _buffer.toString().trim();
    _buffer.clear();
    return rest.isEmpty ? null : rest;
  }

  void clear() => _buffer.clear();
}
