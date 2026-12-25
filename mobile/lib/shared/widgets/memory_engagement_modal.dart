import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../core/services/active_recall_prompt_manager.dart';
import '../../core/theme/app_theme.dart';

/// Centered, reusable prompt surface for user initiated photo or music recall.
class MemoryEngagementModal extends StatefulWidget {
  const MemoryEngagementModal({
    super.key,
    required this.contentId,
    required this.question,
    required this.manager,
    this.imageBytes,
    this.title = 'A little memory',
    this.subtitle,
    this.hint,
    this.onSpeak,
    this.onSpeechCapture,
    this.onContinue,
    this.onShowAnswer,
  });

  final String contentId;
  final String question;
  final ActiveRecallPromptManager manager;
  final Uint8List? imageBytes;
  final String title;
  final String? subtitle;
  final String? hint;
  final VoidCallback? onSpeak;
  final Future<void> Function(ValueChanged<String> onResult)? onSpeechCapture;
  final ValueChanged<String>? onContinue;
  final VoidCallback? onShowAnswer;

  static Future<bool> show(
    BuildContext context, {
    required String contentId,
    required String question,
    ActiveRecallPromptManager? manager,
    Uint8List? imageBytes,
    String title = 'A little memory',
    String? subtitle,
    String? hint,
    VoidCallback? onSpeak,
    Future<void> Function(ValueChanged<String> onResult)? onSpeechCapture,
    ValueChanged<String>? onContinue,
    VoidCallback? onShowAnswer,
    bool userInitiated = true,
  }) async {
    final coordinator = manager ?? ActiveRecallPromptManager.shared;
    if (!coordinator.begin(contentId, userInitiated: userInitiated)) {
      return false;
    }
    var outcome = RecallPromptOutcome.dismissed;
    try {
      await showDialog<void>(
        context: context,
        barrierDismissible: true,
        barrierColor: Colors.black.withValues(alpha: .58),
        builder: (dialogContext) => MemoryEngagementModal(
          contentId: contentId,
          question: question,
          manager: coordinator,
          imageBytes: imageBytes,
          title: title,
          subtitle: subtitle,
          hint: hint,
          onSpeak: onSpeak,
          onSpeechCapture: onSpeechCapture,
          onContinue: (value) {
            outcome = RecallPromptOutcome.completed;
            onContinue?.call(value);
            Navigator.of(dialogContext).pop();
          },
          onShowAnswer: onShowAnswer,
        ),
      );
    } finally {
      coordinator.finish(contentId, outcome);
    }
    return true;
  }

  @override
  State<MemoryEngagementModal> createState() => _MemoryEngagementModalState();
}

class _MemoryEngagementModalState extends State<MemoryEngagementModal> {
  final _responseController = TextEditingController();
  bool _showHint = false;

  @override
  void dispose() {
    _responseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final width = media.size.width;
    final height = media.size.height;
    final maxWidth = (width < 600 ? width - 28 : 560.0)
        .clamp(160.0, 560.0)
        .toDouble();
    final maxHeight = (height - media.viewInsets.bottom - 32)
        .clamp(120.0, height)
        .toDouble();

    return Dialog(
      insetPadding: const EdgeInsets.all(14),
      backgroundColor: Colors.transparent,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth, maxHeight: maxHeight),
        child: Material(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(22),
          clipBehavior: Clip.antiAlias,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.favorite_border,
                      size: 17,
                      color: AppTheme.goldSoft,
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        widget.title,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close memory prompt',
                      constraints: const BoxConstraints(
                        minWidth: 44,
                        minHeight: 44,
                      ),
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: const Icon(Icons.close, size: 20),
                    ),
                  ],
                ),
                if (widget.imageBytes case final bytes?) ...[
                  const SizedBox(height: 2),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: (maxHeight * .48)
                          .clamp(150.0, 370.0)
                          .toDouble(),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: Image.memory(
                        bytes,
                        fit: BoxFit.contain,
                        semanticLabel: widget.subtitle ?? 'Personal photograph',
                      ),
                    ),
                  ),
                ],
                if (widget.subtitle?.trim().isNotEmpty == true) ...[
                  const SizedBox(height: 8),
                  Text(
                    widget.subtitle!,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
                const SizedBox(height: 8),
                Text(
                  widget.question,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _responseController,
                        textInputAction: TextInputAction.done,
                        decoration: const InputDecoration(
                          hintText: 'Type here…',
                          isDense: true,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.all(Radius.circular(24)),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Semantics(
                      button: true,
                      label: 'Speak your response',
                      child: IconButton.filled(
                        tooltip: 'Speak your response',
                        onPressed: widget.onSpeechCapture == null
                            ? widget.onSpeak
                            : () => widget.onSpeechCapture!((phrase) {
                                if (!mounted) return;
                                setState(
                                  () => _responseController.text = phrase,
                                );
                              }),
                        style: IconButton.styleFrom(
                          backgroundColor: AppTheme.goldSoft,
                          foregroundColor: Colors.black87,
                          minimumSize: const Size(48, 48),
                        ),
                        icon: const Icon(Icons.mic_none),
                      ),
                    ),
                  ],
                ),
                if (_showHint && widget.hint != null) ...[
                  const SizedBox(height: 10),
                  Text(widget.hint!, textAlign: TextAlign.center),
                ],
                const SizedBox(height: 10),
                FilledButton(
                  onPressed: () =>
                      widget.onContinue?.call(_responseController.text.trim()),
                  child: const Text('Continue'),
                ),
                if (widget.hint != null || widget.onShowAnswer != null)
                  TextButton(
                    onPressed:
                        widget.onShowAnswer ??
                        () => setState(() => _showHint = !_showHint),
                    child: Text(
                      widget.onShowAnswer != null
                          ? 'Show me'
                          : (_showHint ? 'Hide hint' : 'Give me a hint'),
                    ),
                  ),
                TextButton(
                  onPressed: () {
                    widget.manager.finish(
                      widget.contentId,
                      RecallPromptOutcome.deferred,
                    );
                    Navigator.of(context).pop();
                  },
                  child: const Text('Maybe later'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
