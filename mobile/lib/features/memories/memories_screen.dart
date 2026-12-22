import 'package:flutter/material.dart';

class MemoryRecord {
  const MemoryRecord(
      {required this.id,
      required this.title,
      required this.story,
      this.isFavorite = false});
  final int id;
  final String title;
  final String story;
  final bool isFavorite;
  MemoryRecord copyWith({String? title, String? story, bool? isFavorite}) =>
      MemoryRecord(
        id: id,
        title: title ?? this.title,
        story: story ?? this.story,
        isFavorite: isFavorite ?? this.isFavorite,
      );
}

class MemoriesScreen extends StatefulWidget {
  const MemoriesScreen({super.key});
  @override
  State<MemoriesScreen> createState() => _MemoriesScreenState();
}

class _MemoriesScreenState extends State<MemoriesScreen> {
  final List<MemoryRecord> _memories = [];
  String _query = '';
  int _nextId = 0;

  List<MemoryRecord> get _visible => _memories.where((memory) {
        final value = _query.trim().toLowerCase();
        return value.isEmpty ||
            memory.title.toLowerCase().contains(value) ||
            memory.story.toLowerCase().contains(value);
      }).toList();

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Row(children: [
            Expanded(
                child: Text('Memories',
                    style: Theme.of(context).textTheme.headlineMedium)),
            FilledButton.icon(
                onPressed: () => _editMemory(),
                icon: const Icon(Icons.add),
                label: const Text('Add memory')),
          ]),
          const SizedBox(height: 16),
          TextField(
            decoration: const InputDecoration(
                labelText: 'Search saved memories',
                prefixIcon: Icon(Icons.search),
                border: OutlineInputBorder()),
            onChanged: (value) => setState(() => _query = value),
          ),
          const SizedBox(height: 16),
          if (_memories.isEmpty)
            const Card(
                child: Padding(
                    padding: EdgeInsets.all(22),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.photo_library_outlined, size: 42),
                          SizedBox(height: 12),
                          Text('Your stories, photos, and moments',
                              style: TextStyle(
                                  fontSize: 21, fontWeight: FontWeight.w700)),
                          SizedBox(height: 8),
                          Text(
                              'Nothing has been saved here yet. Add a story whenever you are ready.'),
                        ])))
          else if (_visible.isEmpty)
            const Padding(
                padding: EdgeInsets.all(24),
                child: Text('No saved memories match that search.'))
          else
            ..._visible.map(_memoryCard),
          const SizedBox(height: 8),
          const Text(
              'Saved on this device for this session. Cloud sync and photo attachments are not connected yet.'),
        ],
      );

  Widget _memoryCard(MemoryRecord memory) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                  child: Text(memory.title,
                      style: const TextStyle(
                          fontSize: 20, fontWeight: FontWeight.w700))),
              IconButton(
                  tooltip:
                      memory.isFavorite ? 'Remove favourite' : 'Mark favourite',
                  onPressed: () =>
                      _replace(memory.copyWith(isFavorite: !memory.isFavorite)),
                  icon: Icon(memory.isFavorite
                      ? Icons.favorite
                      : Icons.favorite_border)),
              PopupMenuButton<String>(
                  onSelected: (value) {
                    if (value == 'edit') _editMemory(memory);
                    if (value == 'delete') _deleteMemory(memory);
                  },
                  itemBuilder: (_) => const [
                        PopupMenuItem(value: 'edit', child: Text('Edit')),
                        PopupMenuItem(value: 'delete', child: Text('Delete'))
                      ]),
            ]),
            Text(memory.story, style: Theme.of(context).textTheme.bodyLarge),
          ]),
        ),
      );

  Future<void> _editMemory([MemoryRecord? existing]) async {
    final result = await showDialog<({String title, String story})>(
      context: context,
      builder: (context) => _MemoryEditorDialog(memory: existing),
    );
    if (result != null &&
        result.title.trim().isNotEmpty &&
        result.story.trim().isNotEmpty) {
      setState(() {
        if (existing == null) {
          _memories.insert(
              0,
              MemoryRecord(
                  id: _nextId++,
                  title: result.title.trim(),
                  story: result.story.trim()));
        } else {
          final index = _memories.indexWhere((item) => item.id == existing.id);
          if (index >= 0) {
            _memories[index] = existing.copyWith(
                title: result.title.trim(), story: result.story.trim());
          }
        }
      });
    }
  }

  void _replace(MemoryRecord next) => setState(() {
        final index = _memories.indexWhere((item) => item.id == next.id);
        if (index >= 0) _memories[index] = next;
      });

  Future<void> _deleteMemory(MemoryRecord memory) async {
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
              title: const Text('Delete this memory?'),
              content: const Text('This removes the memory from this session.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('Keep')),
                FilledButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('Delete'))
              ],
            ));
    if (confirmed == true) {
      setState(() => _memories.removeWhere((item) => item.id == memory.id));
    }
  }
}

class _MemoryEditorDialog extends StatefulWidget {
  const _MemoryEditorDialog({this.memory});
  final MemoryRecord? memory;

  @override
  State<_MemoryEditorDialog> createState() => _MemoryEditorDialogState();
}

class _MemoryEditorDialogState extends State<_MemoryEditorDialog> {
  late final TextEditingController _title =
      TextEditingController(text: widget.memory?.title ?? '');
  late final TextEditingController _story =
      TextEditingController(text: widget.memory?.story ?? '');

  @override
  void dispose() {
    _title.dispose();
    _story.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.memory == null ? 'Add a memory' : 'Edit memory'),
        content: SizedBox(
            width: 440,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(
                  controller: _title,
                  autofocus: true,
                  maxLength: 100,
                  decoration: const InputDecoration(labelText: 'Title')),
              TextField(
                  controller: _story,
                  minLines: 3,
                  maxLines: 7,
                  maxLength: 3000,
                  decoration:
                      const InputDecoration(labelText: 'Story or note')),
            ])),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(
                  context, (title: _title.text, story: _story.text)),
              child: const Text('Save')),
        ],
      );
}
