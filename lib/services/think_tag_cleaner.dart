/// Strips Qwen/DeepSeek think markers that sometimes leak into the visible
/// reply after LiteRT-LM / flutter_gemma have already handled reasoning.
class ThinkTagCleaner {
  const ThinkTagCleaner._();

  static final RegExp _block = RegExp(
    r'<think\b[^>]*>[\s\S]*?</think>',
    caseSensitive: false,
  );

  static final RegExp _orphan = RegExp(
    r'</?think\b[^>]*>',
    caseSensitive: false,
  );

  /// Incomplete tag at the end of a streaming buffer, e.g. `</th` or `<thi`.
  static final RegExp _partialTrailing = RegExp(
    r'</?(?:t(?:h(?:i(?:n(?:k(?:\b[^>]*)?)?)?)?)?)?$',
    caseSensitive: false,
  );

  /// Unclosed `<think>…` run still being streamed.
  static final RegExp _openTrailing = RegExp(
    r'<think\b[^>]*>[\s\S]*$',
    caseSensitive: false,
  );

  /// Returns [text] with think blocks/tags removed.
  ///
  /// When [streaming] is true, incomplete trailing markers are hidden so the
  /// bubble does not flash raw `</think>` mid-token.
  static String clean(String text, {bool streaming = false}) {
    var out = text.replaceAll(_block, '');
    out = out.replaceAll(_orphan, '');
    if (streaming) {
      out = out.replaceAll(_openTrailing, '');
      out = out.replaceAll(_partialTrailing, '');
    }
    return out;
  }

  /// Final pass once generation has finished.
  static String finalize(String text) => clean(text).trim();
}
