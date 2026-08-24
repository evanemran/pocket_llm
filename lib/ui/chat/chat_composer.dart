import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/core_providers.dart';
import '../../services/voice/speech_service.dart';
import '../theme/app_theme.dart';

/// The rounded input pill: text field, push-to-talk mic, and a circular button
/// that sends while idle and stops while a reply is streaming.
class ChatComposer extends ConsumerStatefulWidget {
  const ChatComposer({
    super.key,
    required this.enabled,
    required this.isGenerating,
    required this.onSend,
    required this.onStop,
  });

  final bool enabled;
  final bool isGenerating;
  final ValueChanged<String> onSend;
  final VoidCallback onStop;

  @override
  ConsumerState<ChatComposer> createState() => _ChatComposerState();
}

class _ChatComposerState extends ConsumerState<ChatComposer> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focus = FocusNode();

  StreamSubscription<Transcript>? _listenSub;
  bool _listening = false;

  /// Text already in the field when dictation began, so partial transcripts
  /// append rather than overwrite.
  String _textBeforeDictation = '';

  @override
  void dispose() {
    _listenSub?.cancel();
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _submit() {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    if (ref.read(settingsProvider).vibration) HapticFeedback.lightImpact();
    _controller.clear();
    widget.onSend(text);
  }

  Future<void> _toggleDictation() async {
    if (_listening) {
      await _stopDictation();
      return;
    }

    final recognizer = ref.read(speechRecognizerProvider);
    _textBeforeDictation = _controller.text;

    setState(() => _listening = true);
    if (ref.read(settingsProvider).vibration) HapticFeedback.selectionClick();

    _listenSub = recognizer.listen().listen(
      (transcript) {
        final prefix = _textBeforeDictation.isEmpty
            ? ''
            : '${_textBeforeDictation.trimRight()} ';
        _controller.value = TextEditingValue(
          text: '$prefix${transcript.text}',
          selection: TextSelection.collapsed(
            offset: prefix.length + transcript.text.length,
          ),
        );
      },
      onError: (Object e) {
        if (!mounted) return;
        setState(() => _listening = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              e is SpeechUnavailable
                  ? e.message
                  : 'Speech recognition failed: $e',
            ),
          ),
        );
      },
      onDone: () {
        if (mounted) setState(() => _listening = false);
      },
    );
  }

  Future<void> _stopDictation() async {
    await ref.read(speechRecognizerProvider).stop();
    await _listenSub?.cancel();
    _listenSub = null;
    if (mounted) setState(() => _listening = false);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screen,
        8,
        AppSpacing.screen,
        8,
      ),
      color: theme.scaffoldBackgroundColor,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF1C232D)
                    : const Color(0xFFEFF2F5),
                borderRadius: BorderRadius.circular(AppRadius.composer),
                border: _listening
                    ? Border.all(color: accent.withValues(alpha: 0.6))
                    : null,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      focusNode: _focus,
                      enabled: widget.enabled,
                      minLines: 1,
                      maxLines: 5,
                      textInputAction: TextInputAction.newline,
                      keyboardType: TextInputType.multiline,
                      style: theme.textTheme.bodyLarge,
                      decoration: InputDecoration(
                        hintText: _listening
                            ? 'Listening…'
                            : 'Type a message...',
                        filled: false,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 13,
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: widget.enabled ? _toggleDictation : null,
                    tooltip: _listening ? 'Stop dictation' : 'Dictate',
                    icon: Icon(
                      _listening ? Icons.stop_circle_outlined : Icons.mic_none,
                      color: _listening
                          ? accent
                          : theme.textTheme.bodySmall?.color,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          _SendButton(
            isGenerating: widget.isGenerating,
            enabled: widget.enabled,
            onSend: _submit,
            onStop: widget.onStop,
          ),
        ],
      ),
    );
  }
}

class _SendButton extends StatelessWidget {
  const _SendButton({
    required this.isGenerating,
    required this.enabled,
    required this.onSend,
    required this.onStop,
  });

  final bool isGenerating;
  final bool enabled;
  final VoidCallback onSend;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    final active = isGenerating || enabled;

    return Material(
      color: active ? accent : accent.withValues(alpha: 0.3),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: isGenerating ? onStop : (enabled ? onSend : null),
        child: SizedBox(
          width: 46,
          height: 46,
          child: Icon(
            isGenerating ? Icons.stop : Icons.send_rounded,
            size: 21,
            color: const Color(0xFF06210F),
          ),
        ),
      ),
    );
  }
}
