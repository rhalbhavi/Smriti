import 'package:flutter/material.dart';

import '../../core/models/gentle_recall.dart';
import '../../core/services/gentle_recall_service.dart';
import '../../core/theme/app_theme.dart';

class GentleRecallCard extends StatefulWidget {
  const GentleRecallCard({
    super.key,
    required this.contextData,
    required this.service,
    this.onStorySaved,
    this.onOpenChat,
    this.onDismiss,
    this.contributor,
    this.title = 'A Little Memory',
  });

  final GentleRecallContext contextData;
  final GentleRecallService service;
  final ValueChanged<RecallStory>? onStorySaved;
  final ValueChanged<GentleRecallContext>? onOpenChat;
  final VoidCallback? onDismiss;
  final String? contributor;
  final String title;

  @override
  State<GentleRecallCard> createState() => _GentleRecallCardState();
}

class _GentleRecallCardState extends State<GentleRecallCard> {
  bool _dismissed = false;
  bool _showHint = false;
  RecallPromptStyle? _style;

  @override
  Widget build(BuildContext context) {
    if (_dismissed) return const SizedBox.shrink();
    final prompt = widget.service.promptFor(
      widget.contextData,
      style: _style,
    );

    return Card(
      color: AppTheme.goldSoft.withValues(alpha: 0.5),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.auto_awesome_outlined),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.title,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                PopupMenuButton<RecallPromptStyle>(
                  tooltip: 'Choose a gentle question style',
                  onSelected: (style) => setState(() => _style = style),
                  itemBuilder: (context) => [
                    for (final style in widget.service.availableStylesFor(
                      widget.contextData,
                      prompt.style,
                    ))
                      PopupMenuItem(
                        value: style,
                        child: Text(_styleLabel(style)),
                      ),
                  ],
                  icon: const Icon(Icons.tune),
                ),
                IconButton(
                  tooltip: 'Skip this suggestion',
                  onPressed: _dismiss,
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(prompt.prompt, style: Theme.of(context).textTheme.bodyLarge),
            if (_showHint && prompt.hint != null) ...[
              const SizedBox(height: 10),
              Text(prompt.hint!, style: Theme.of(context).textTheme.bodyMedium),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                FilledButton.tonalIcon(
                  onPressed: widget.onStorySaved == null ? null : _tellStory,
                  icon: const Icon(Icons.edit_note_outlined),
                  label: const Text('Tell a story'),
                ),
                if (prompt.hintAvailable)
                  TextButton.icon(
                    onPressed: () => setState(() => _showHint = !_showHint),
                    icon: const Icon(Icons.lightbulb_outline),
                    label: Text(_showHint ? 'Hide hint' : 'Give me a hint'),
                  ),
                if (widget.contextData.savedStories.isNotEmpty ||
                    widget.contextData.confirmedDetails.isNotEmpty)
                  TextButton.icon(
                    onPressed: _showDetails,
                    icon: const Icon(Icons.info_outline),
                    label: const Text('Show saved details'),
                  ),
                TextButton(
                  onPressed: _dismiss,
                  child: const Text('Just enjoy'),
                ),
                if (widget.onOpenChat != null)
                  TextButton.icon(
                    onPressed: () => widget.onOpenChat!(widget.contextData),
                    icon: const Icon(Icons.chat_bubble_outline),
                    label: const Text('Talk about this'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _styleLabel(RecallPromptStyle style) => switch (style) {
        RecallPromptStyle.recognition => 'Recognition',
        RecallPromptStyle.supportedRecall => 'With a hint',
        RecallPromptStyle.openRecall => 'Open question',
      };

  void _dismiss() {
    widget.onDismiss?.call();
    setState(() => _dismissed = true);
  }

  Future<void> _tellStory() async {
    final story = await showGentleRecallStoryEditor(
      context,
      contextData: widget.contextData,
      contributor: widget.contributor,
    );
    if (story == null || !mounted) return;
    widget.onStorySaved?.call(story);
    widget.onDismiss?.call();
    setState(() => _dismissed = true);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('I saved this story for this session.')),
    );
  }

  Future<void> _showDetails() async {
    final details = widget.service.detailsFor(widget.contextData);
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Saved details'),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final detail in details) ...[
                  Text(detail),
                  const SizedBox(height: 12),
                ]
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }
}

Future<RecallStory?> showGentleRecallStoryEditor(
  BuildContext context, {
  required GentleRecallContext contextData,
  String? contributor,
  String? initialText,
  String? initialTitle,
}) async {
  final titleController = TextEditingController(
    text: initialTitle ??
        (contextData.subject.trim().isEmpty
            ? 'A memory'
            : 'A memory about ${contextData.subject}'),
  );
  final storyController = TextEditingController(text: initialText ?? '');
  final result = await showDialog<({String title, String text})>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        title: const Text('Tell Smriti a story'),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleController,
                  maxLength: 120,
                  decoration: const InputDecoration(labelText: 'Story title'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: storyController,
                  minLines: 3,
                  maxLines: 8,
                  maxLength: 6000,
                  textCapitalization: TextCapitalization.sentences,
                  onChanged: (_) => setDialogState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'My story',
                    helperText:
                        'I can type or use my device keyboard dictation.',
                    alignLabelWithHint: true,
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: storyController.text.trim().isEmpty
                ? null
                : () => Navigator.pop(context, (
                      title: titleController.text.trim(),
                      text: storyController.text.trim(),
                    )),
            child: const Text('Save story'),
          ),
        ],
      ),
    ),
  );
  titleController.dispose();
  storyController.dispose();

  if (result == null || result.text.trim().isEmpty) return null;
  return RecallStory(
    id: DateTime.now().microsecondsSinceEpoch.toString(),
    title: result.title.trim().isEmpty ? 'A memory' : result.title.trim(),
    text: result.text.trim(),
    contextType: contextData.type,
    contentId: contextData.contentId,
    contributor: contributor,
    createdAt: DateTime.now(),
  );
}
