import 'package:flutter/material.dart';

import '../../core/models/gentle_recall.dart';
import '../../core/services/gentle_recall_service.dart';
import '../../core/services/family_circle_service.dart';
import '../../shared/widgets/gentle_recall_card.dart';

class MemoriesScreen extends StatefulWidget {
  const MemoriesScreen({
    super.key,
    this.stories = const [],
    this.conflicts = const [],
    this.onConflictResolved,
    this.onStorySaved,
    this.onStoryUpdated,
    this.onStoryDeleted,
    this.recallService,
    this.recallSuggestionsEnabled = true,
    this.contributor,
  });

  final List<RecallStory> stories;
  final List<RecallStoryConflict> conflicts;
  final void Function(RecallStoryConflict, RecallStory)? onConflictResolved;
  final ValueChanged<RecallStory>? onStorySaved;
  final ValueChanged<RecallStory>? onStoryUpdated;
  final ValueChanged<RecallStory>? onStoryDeleted;
  final GentleRecallService? recallService;
  final bool recallSuggestionsEnabled;
  final String? contributor;

  @override
  State<MemoriesScreen> createState() => _MemoriesScreenState();
}

class _MemoriesScreenState extends State<MemoriesScreen> {
  final List<RecallStory> _localStories = [];
  late final GentleRecallService _recallService =
      widget.recallService ?? GentleRecallService();
  final FamilyCircleService _familyCircleService = FamilyCircleService();
  String _query = '';

  List<RecallStory> get _stories =>
      widget.onStorySaved == null ? _localStories : widget.stories;

  List<RecallStory> get _visible => _stories.where((story) {
    final value = _query.trim().toLowerCase();
    return value.isEmpty ||
        story.title.toLowerCase().contains(value) ||
        story.text.toLowerCase().contains(value);
  }).toList();

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(22, 20, 22, 16),
    children: [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              'Memories',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
          ),
          FilledButton.icon(
            onPressed: () => _editStory(),
            icon: const Icon(Icons.add),
            label: const Text('Add memory'),
            style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
          ),
        ],
      ),
      const SizedBox(height: 16),
      for (final conflict in widget.conflicts) _conflictCard(conflict),
      TextField(
        decoration: const InputDecoration(
          labelText: 'Search saved memories',
          prefixIcon: Icon(Icons.search),
          border: OutlineInputBorder(),
        ),
        onChanged: (value) => setState(() => _query = value),
      ),
      const SizedBox(height: 16),
      if (_stories.isEmpty)
        const Card(
          child: Padding(
            padding: EdgeInsets.all(22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.photo_library_outlined, size: 42),
                SizedBox(height: 12),
                Text(
                  'Your stories, photos, and moments',
                  style: TextStyle(fontSize: 23, fontWeight: FontWeight.w700),
                ),
                SizedBox(height: 8),
                Text(
                  'Nothing has been saved here yet. Add a story whenever you are ready.',
                ),
              ],
            ),
          ),
        )
      else if (_visible.isEmpty)
        const Padding(
          padding: EdgeInsets.all(24),
          child: Text('No saved memories match that search.'),
        )
      else ...[
        if (widget.recallSuggestionsEnabled)
          GentleRecallCard(
            contextData: GentleRecallContext(
              type: RecallContextType.generalChat,
              subject: 'a saved story',
              savedStories: _visible,
              languageCode: Localizations.localeOf(context).languageCode,
            ),
            service: _recallService,
            contributor: widget.contributor,
            onStorySaved: widget.onStorySaved ?? _addLocalStory,
          ),
        ..._visible.map(_storyCard),
      ],
      const SizedBox(height: 8),
      const Text('Saved stories sync privately with your signed-in account.'),
    ],
  );

  Widget _conflictCard(RecallStoryConflict conflict) => Card(
    color: Theme.of(context).colorScheme.tertiaryContainer,
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Choose which version to keep',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          const Text('This story changed on more than one device.'),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () => _showConflictVersions(conflict),
            child: const Text('Review versions'),
          ),
        ],
      ),
    ),
  );

  Future<void> _showConflictVersions(RecallStoryConflict conflict) async {
    final selected = await showDialog<RecallStory>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Choose a story version'),
        content: SizedBox(
          width: 480,
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final option in [
                conflict.localVersion,
                conflict.remoteVersion,
              ])
                Card(
                  child: ListTile(
                    title: Text(option.title),
                    subtitle: Text(
                      option.text,
                      maxLines: 5,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onTap: () => Navigator.pop(context, option),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Decide later'),
          ),
        ],
      ),
    );
    if (selected != null) widget.onConflictResolved?.call(conflict, selected);
  }

  Widget _storyCard(RecallStory story) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  story.title,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                tooltip: story.isFavorite
                    ? 'Remove favourite'
                    : 'Mark favourite',
                onPressed: () =>
                    _updateStory(story.copyWith(isFavorite: !story.isFavorite)),
                icon: Icon(
                  story.isFavorite ? Icons.favorite : Icons.favorite_border,
                ),
              ),
              PopupMenuButton<String>(
                onSelected: (value) {
                  if (value == 'edit') _editStory(story);
                  if (value == 'delete') _deleteStory(story);
                  if (value == 'share') _shareStory(story);
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: 'share',
                    child: Text('Share with Family Circle'),
                  ),
                  PopupMenuItem(value: 'edit', child: Text('Edit')),
                  PopupMenuItem(value: 'delete', child: Text('Delete')),
                ],
              ),
            ],
          ),
          Text(story.text, style: Theme.of(context).textTheme.bodyLarge),
          const SizedBox(height: 8),
          Text(
            _sourceLabel(story),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    ),
  );

  Future<void> _shareStory(RecallStory story) async {
    try {
      final circles = await _familyCircleService.load();
      if (!mounted) return;
      if (circles.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Create or join a Family Circle before sharing.'),
          ),
        );
        return;
      }
      final circle = await showDialog<FamilyCircleMembership>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Share this story'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '“${story.title}” will be copied to the circle. Members can read the shared copy; your private story stays yours.',
              ),
              const SizedBox(height: 12),
              for (final item in circles)
                ListTile(
                  title: Text(item.name),
                  onTap: () => Navigator.pop(context, item),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
          ],
        ),
      );
      if (circle == null) return;
      await _familyCircleService.shareStory(
        circleId: circle.circleId,
        storyId: story.id,
        title: story.title,
        text: story.text,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Story shared with ${circle.name}.')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not share this story. Check your connection and try again.',
            ),
          ),
        );
      }
    }
  }

  String _sourceLabel(RecallStory story) => switch (story.source) {
    RecallStorySource.user =>
      story.contributor == null
          ? 'Shared by me'
          : 'Shared by ${story.contributor}',
    RecallStorySource.family =>
      'Family contribution${story.contributor == null ? '' : ' by ${story.contributor}'}',
    RecallStorySource.aiSummary => 'AI summary of saved stories',
  };

  Future<void> _editStory([RecallStory? existing]) async {
    final contextData = GentleRecallContext(
      type: existing?.contextType ?? RecallContextType.story,
      subject: existing?.title ?? 'this memory',
      contentId: existing?.contentId,
    );
    final edited = await showGentleRecallStoryEditor(
      context,
      contextData: contextData,
      contributor: widget.contributor,
      initialTitle: existing?.title,
      initialText: existing?.text,
    );
    if (edited == null || !mounted) return;
    if (existing == null) {
      final story = RecallStory(
        id: edited.id,
        title: edited.title,
        text: edited.text,
        contextType: RecallContextType.story,
        contributor: edited.contributor,
        createdAt: edited.createdAt,
      );
      if (widget.onStorySaved != null) {
        widget.onStorySaved!(story);
      } else {
        _addLocalStory(story);
      }
    } else {
      _updateStory(existing.copyWith(title: edited.title, text: edited.text));
    }
  }

  void _addLocalStory(RecallStory story) =>
      setState(() => _localStories.insert(0, story));

  void _updateStory(RecallStory story) {
    if (widget.onStoryUpdated != null) {
      widget.onStoryUpdated!(story);
      return;
    }
    setState(() {
      final index = _localStories.indexWhere((item) => item.id == story.id);
      if (index >= 0) _localStories[index] = story;
    });
  }

  Future<void> _deleteStory(RecallStory story) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this memory?'),
        content: const Text('This removes the story from this app session.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    if (widget.onStoryDeleted != null) {
      widget.onStoryDeleted!(story);
    } else {
      setState(() => _localStories.removeWhere((item) => item.id == story.id));
    }
  }
}
