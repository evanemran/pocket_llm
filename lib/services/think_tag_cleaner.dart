/// Cleans raw LiteRT / Qwen tokens that leak into the visible chat reply.
///
/// The Android LiteRT-LM path does not strip stop markers the way iOS does, so
/// `<|endoftext|>` and orphan `</think>` tags otherwise show up in the bubble
/// and — worse — get written into the native conversation history, poisoning
/// the next turn.
class ModelOutputCleaner {
  const ModelOutputCleaner._();

  static const List<String> stopTokens = <String>[
    '<|endoftext|>',
    '<|im_end|>',
    '<|im_start|>',
    '<end_of_turn>',
    '<|end|>',
    '<|eot_id|>',
    '<eos>',
  ];

  static final RegExp _thinkBlock = RegExp(
    r'<think\b[^>]*>[\s\S]*?</think>',
    caseSensitive: false,
  );

  static final RegExp _thinkOrphan = RegExp(
    r'</?think\b[^>]*>',
    caseSensitive: false,
  );

  static final RegExp _partialThinkTrailing = RegExp(
    r'</?(?:t(?:h(?:i(?:n(?:k(?:\b[^>]*)?)?)?)?)?)?$',
    caseSensitive: false,
  );

  static final RegExp _openThinkTrailing = RegExp(
    r'<think\b[^>]*>[\s\S]*$',
    caseSensitive: false,
  );

  /// True when [text] already contains a completed stop marker.
  static bool containsStopToken(String text) {
    for (final stop in stopTokens) {
      if (text.contains(stop)) return true;
    }
    return false;
  }

  /// Cuts the reply at the first stop marker (the marker and everything after
  /// it are discarded — past-EOS text is not a real answer).
  static String truncateAtStopToken(String text) {
    var out = text;
    var cut = out.length;
    for (final stop in stopTokens) {
      final i = out.indexOf(stop);
      if (i >= 0 && i < cut) cut = i;
    }
    if (cut < out.length) out = out.substring(0, cut);
    return out;
  }

  /// Returns [text] with think markers removed and stop tokens truncated.
  ///
  /// When [streaming] is true, incomplete trailing think tags are hidden so
  /// the bubble does not flash raw markup mid-token.
  static String clean(String text, {bool streaming = false}) {
    var out = truncateAtStopToken(text);
    out = out.replaceAll(_thinkBlock, '');
    out = out.replaceAll(_thinkOrphan, '');
    if (streaming) {
      out = out.replaceAll(_openThinkTrailing, '');
      out = out.replaceAll(_partialThinkTrailing, '');
      // Hide a partial stop token at the tail (e.g. `<|endo`).
      out = _stripPartialStopSuffix(out);
    }
    return out;
  }

  static String finalize(String text) => clean(text).trim();

  static String _stripPartialStopSuffix(String text) {
    for (final stop in stopTokens) {
      for (var i = stop.length - 1; i >= 1; i--) {
        final prefix = stop.substring(0, i);
        if (text.endsWith(prefix)) {
          return text.substring(0, text.length - prefix.length);
        }
      }
    }
    return text;
  }
}

/// Backwards-compatible name used by earlier chat fixes.
typedef ThinkTagCleaner = ModelOutputCleaner;
