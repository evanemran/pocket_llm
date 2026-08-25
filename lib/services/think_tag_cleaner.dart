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
    // Fullwidth-pipe variants some Qwen tokenizers decode to.
    '<｜endoftext｜>',
    '<｜im_end｜>',
    '<｜im_start｜>',
  ];

  static final RegExp _stopTokenPattern = RegExp(
    r'<\|?endoftext\|?>|'
    r'<\|im_(?:end|start)\|>|'
    r'<｜(?:endoftext|im_end|im_start)｜>|'
    r'<end_of_turn>|'
    r'<\|end\|>|'
    r'<\|eot_id\|>|'
    r'<eos>',
    caseSensitive: false,
  );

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

  static final List<RegExp> _fillerPatterns = <RegExp>[
    RegExp(
      r'let me know if you.{0,40}(help|assist|another way)',
      caseSensitive: false,
    ),
    RegExp(
      r"i'?m here to help",
      caseSensitive: false,
    ),
    RegExp(
      r'sure!? let me know how i can assist',
      caseSensitive: false,
    ),
  ];

  /// True when [text] already contains a completed stop marker.
  static bool containsStopToken(String text) =>
      _stopTokenPattern.hasMatch(text);

  /// Cuts the reply at the first stop marker (the marker and everything after
  /// it are discarded — past-EOS text is not a real answer).
  static String truncateAtStopToken(String text) {
    final match = _stopTokenPattern.firstMatch(text);
    if (match == null) return text;
    return text.substring(0, match.start);
  }

  /// True when the model is stuck repeating one character or a tiny n-gram.
  ///
  /// Catches the "1000" + infinite `0` failure mode on Qwen3 0.6B.
  static bool isRunawayRepetition(String text) {
    if (text.length < 48) return false;

    final tail = text.substring(text.length - 48);
    if (tail.split('').toSet().length == 1) return true;

    for (final n in <int>[1, 2, 3, 4, 8]) {
      if (tail.length < n * 6) continue;
      final unit = tail.substring(tail.length - n);
      var repeats = 0;
      for (var i = tail.length; i >= n; i -= n) {
        if (tail.substring(i - n, i) != unit) break;
        repeats++;
      }
      if (repeats >= 6) return true;
    }
    return false;
  }

  /// Drops a runaway suffix so the bubble keeps any real text before the loop.
  static String trimRunawaySuffix(String text) {
    if (text.length < 48) return text;

    final ch = text[text.length - 1];
    var trailing = 0;
    for (var i = text.length - 1; i >= 0 && text[i] == ch; i--) {
      trailing++;
    }

    if (trailing >= 24) {
      // Keep at most 3 of the repeated character (so "1000" survives a zero loop).
      final keep = text.length - trailing + 3;
      return text.substring(0, keep.clamp(0, text.length));
    }

    if (!isRunawayRepetition(text)) return text;

    // N-gram loop: drop the last 48 characters of the repeating tail.
    return text.substring(0, text.length - 48);
  }

  /// Assistant replies that should not be replayed into the next prompt.
  static bool isUnusableAssistantReply(String text) {
    final cleaned = finalize(text);
    if (cleaned.isEmpty) return true;
    if (containsStopToken(text)) return true;
    if (isRunawayRepetition(cleaned)) return true;
    // Mostly one repeated character (e.g. a wall of zeros).
    if (cleaned.length >= 32) {
      final counts = <String, int>{};
      for (final r in cleaned.runes) {
        final s = String.fromCharCode(r);
        counts[s] = (counts[s] ?? 0) + 1;
      }
      final top = counts.values.fold<int>(0, (a, b) => a > b ? a : b);
      if (top / cleaned.length > 0.7) return true;
    }
    for (final pattern in _fillerPatterns) {
      if (pattern.hasMatch(cleaned) && cleaned.length < 160) return true;
    }
    return false;
  }

  /// Returns [text] with think markers removed and stop tokens truncated.
  ///
  /// When [streaming] is true, incomplete trailing think tags are hidden so
  /// the bubble does not flash raw markup mid-token.
  static String clean(String text, {bool streaming = false}) {
    var out = truncateAtStopToken(text);
    out = out.replaceAll(_thinkBlock, '');
    out = out.replaceAll(_thinkOrphan, '');
    out = trimRunawaySuffix(out);
    if (streaming) {
      out = out.replaceAll(_openThinkTrailing, '');
      out = out.replaceAll(_partialThinkTrailing, '');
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
