import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../core/models/gentle_recall.dart';
import '../../core/services/gentle_recall_service.dart';
import '../memories/memories_screen.dart';
import '../../shared/widgets/gentle_recall_card.dart';

class _PhotoItem {
  _PhotoItem({required this.name, required this.bytes, required this.addedAt});
  final String name;
  final Uint8List bytes;
  final DateTime addedAt;
  final Set<String> people = {};
  String? album;
}

class PhotosScreen extends StatefulWidget {
  const PhotosScreen({
    super.key,
    this.recallService,
    this.recallStories = const [],
    this.recallSuggestionsEnabled = true,
    this.contributor,
    this.onRecallStorySaved,
    this.onRecallStoryUpdated,
    this.onRecallStoryDeleted,
    this.onOpenChatWithContext,
  });

  final GentleRecallService? recallService;
  final List<RecallStory> recallStories;
  final bool recallSuggestionsEnabled;
  final String? contributor;
  final ValueChanged<RecallStory>? onRecallStorySaved;
  final ValueChanged<RecallStory>? onRecallStoryUpdated;
  final ValueChanged<RecallStory>? onRecallStoryDeleted;
  final ValueChanged<GentleRecallContext>? onOpenChatWithContext;

  @override
  State<PhotosScreen> createState() => _PhotosScreenState();
}

class _PhotosScreenState extends State<PhotosScreen>
    with SingleTickerProviderStateMixin {
  late final GentleRecallService _recallService =
      widget.recallService ?? GentleRecallService();
  final List<_PhotoItem> _photos = [];
  final List<String> _albums = [];
  late final TabController _tabs = TabController(length: 5, vsync: this);
  String? _albumFilter;

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _createAlbum() async {
    final controller = TextEditingController();
    final value = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
              title: const Text('Create an album'),
              content: TextField(
                  controller: controller,
                  autofocus: true,
                  maxLength: 100,
                  decoration: const InputDecoration(labelText: 'Album name')),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancel')),
                FilledButton(
                    onPressed: () =>
                        Navigator.pop(context, controller.text.trim()),
                    child: const Text('Create'))
              ],
            ));
    controller.dispose();
    if (value != null &&
        value.isNotEmpty &&
        !_albums.contains(value) &&
        mounted) {
      setState(() => _albums.add(value));
    }
  }

  List<_PhotoItem> get _filteredPhotos => _photos
      .where((photo) => _albumFilter == null || photo.album == _albumFilter)
      .toList();

  @override
  Widget build(BuildContext context) => Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 16, 12, 0),
          child: Row(children: [
            Expanded(
                child: Text('Photos',
                    style: Theme.of(context).textTheme.headlineMedium)),
            IconButton(
                tooltip: 'Create album',
                onPressed: _createAlbum,
                icon: const Icon(Icons.create_new_folder_outlined)),
          ]),
        ),
        TabBar(controller: _tabs, isScrollable: true, tabs: const [
          Tab(text: 'Gallery'),
          Tab(text: 'Albums'),
          Tab(text: 'People & Faces'),
          Tab(text: 'By year'),
          Tab(text: 'Stories')
        ]),
        Expanded(
            child: TabBarView(controller: _tabs, children: [
          _gallery(),
          _albumView(),
          _peopleView(),
          _yearsView(),
          MemoriesScreen(
            stories: widget.recallStories,
            onStorySaved: widget.onRecallStorySaved,
            onStoryUpdated: widget.onRecallStoryUpdated,
            onStoryDeleted: widget.onRecallStoryDeleted,
            recallService: _recallService,
            recallSuggestionsEnabled: widget.recallSuggestionsEnabled,
            contributor: widget.contributor,
          )
        ])),
      ]);

  Widget _gallery() => _photos.isEmpty
      ? _empty(
          'Your photo collection',
          'Your photos will appear here when available.',
          Icons.photo_library_outlined)
      : Column(children: [
          if (_albums.isNotEmpty)
            SizedBox(
                height: 58,
                child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    children: [
                      Padding(
                          padding: const EdgeInsets.all(6),
                          child: FilterChip(
                              label: const Text('All photos'),
                              selected: _albumFilter == null,
                              onSelected: (_) =>
                                  setState(() => _albumFilter = null))),
                      for (final album in _albums)
                        Padding(
                            padding: const EdgeInsets.all(6),
                            child: FilterChip(
                                label: Text(album),
                                selected: _albumFilter == album,
                                onSelected: (_) =>
                                    setState(() => _albumFilter = album))),
                    ])),
          Expanded(
              child: GridView.builder(
                  padding: const EdgeInsets.all(12),
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 220,
                      crossAxisSpacing: 10,
                      mainAxisSpacing: 10),
                  itemCount: _filteredPhotos.length,
                  itemBuilder: (context, index) {
                    final photo = _filteredPhotos[index];
                    return Semantics(
                        label: photo.name,
                        button: true,
                        child: InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: () => _openViewer(photo),
                            child: ClipRRect(
                                borderRadius: BorderRadius.circular(16),
                                child: Image.memory(photo.bytes,
                                    fit: BoxFit.cover))));
                  })),
        ]);

  Widget _albumView() => _albums.isEmpty
      ? _empty('Your albums', 'Create an album to organize your photos.',
          Icons.collections_outlined, _createAlbum)
      : ListView(padding: const EdgeInsets.all(16), children: [
          for (final album in _albums)
            Card(
                child: ListTile(
                    leading: const Icon(Icons.photo_album_outlined),
                    title: Text(album),
                    subtitle: Text(
                        '${_photos.where((photo) => photo.album == album).length} photos'),
                    trailing: PopupMenuButton<String>(
                        onSelected: (action) {
                          if (action == 'open') {
                            setState(() => _albumFilter = album);
                            _tabs.animateTo(0);
                          }
                          if (action == 'rename') _renameAlbum(album);
                          if (action == 'delete') _deleteAlbum(album);
                        },
                        itemBuilder: (_) => const [
                              PopupMenuItem(
                                  value: 'open', child: Text('Open album')),
                              PopupMenuItem(
                                  value: 'rename', child: Text('Rename')),
                              PopupMenuItem(
                                  value: 'delete', child: Text('Delete album'))
                            ]))),
        ]);

  Widget _peopleView() {
    final names = _photos.expand((photo) => photo.people).toSet().toList()
      ..sort();
    if (names.isEmpty) {
      return _empty(
          'People & Faces',
          'People you identify in photos will appear here.',
          Icons.face_retouching_natural_outlined);
    }
    return ListView(padding: const EdgeInsets.all(16), children: [
      for (final name in names)
        Card(
            child: ListTile(
                leading: const CircleAvatar(child: Icon(Icons.person_outline)),
                title: Text(name),
                subtitle: Text(
                    '${_photos.where((photo) => photo.people.contains(name)).length} tagged photos'),
                onTap: () => _showPerson(name)))
    ]);
  }

  Widget _yearsView() {
    final years = _photos.map((photo) => photo.addedAt.year).toSet().toList()
      ..sort((a, b) => b.compareTo(a));
    if (years.isEmpty) {
      return _empty(
          'Yearly collections',
          'Photos are grouped into yearly collections when available.',
          Icons.calendar_month_outlined);
    }
    return ListView(padding: const EdgeInsets.all(16), children: [
      for (final year in years)
        Card(
            child: ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: Text('$year'),
                subtitle: Text(
                    '${_photos.where((photo) => photo.addedAt.year == year).length} photos')))
    ]);
  }

  Widget _empty(String title, String message, IconData icon,
          [VoidCallback? action]) =>
      Center(
          child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Icon(icon, size: 52),
                const SizedBox(height: 12),
                Text(title, style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 8),
                Text(message, textAlign: TextAlign.center),
                if (action != null) ...[
                  const SizedBox(height: 16),
                  OutlinedButton(
                      onPressed: action, child: const Text('Create album')),
                ],
              ])));

  Future<void> _openViewer(_PhotoItem photo) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => _PhotoViewer(
            photo: photo,
            albums: _albums,
            recallService: _recallService,
            recallStories: widget.recallStories,
            recallSuggestionsEnabled: widget.recallSuggestionsEnabled,
            contributor: widget.contributor,
            onRecallStorySaved: widget.onRecallStorySaved,
            onOpenChatWithContext: widget.onOpenChatWithContext,
            onChanged: () {
              if (mounted) setState(() {});
            })));
    if (mounted) setState(() {});
  }

  void _showPerson(String name) => showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
              title: Text(name),
              content: SizedBox(
                  width: 420,
                  child: Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final photo
                        in _photos.where((item) => item.people.contains(name)))
                      ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Image.memory(photo.bytes,
                              width: 100, height: 100, fit: BoxFit.cover))
                  ])),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Close'))
              ]));

  Future<void> _renameAlbum(String oldName) async {
    final controller = TextEditingController(text: oldName);
    final next = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
                title: const Text('Rename album'),
                content: TextField(controller: controller),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Cancel')),
                  FilledButton(
                      onPressed: () =>
                          Navigator.pop(context, controller.text.trim()),
                      child: const Text('Save'))
                ]));
    controller.dispose();
    if (next != null && next.isNotEmpty && mounted) {
      setState(() {
        final index = _albums.indexOf(oldName);
        _albums[index] = next;
        for (final photo in _photos.where((item) => item.album == oldName)) {
          photo.album = next;
        }
        if (_albumFilter == oldName) _albumFilter = next;
      });
    }
  }

  Future<void> _deleteAlbum(String album) async {
    final confirm = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
                title: const Text('Delete album?'),
                content: const Text(
                    'Photos stay in your gallery; only this album is removed.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Keep')),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Delete'))
                ]));
    if (confirm == true && mounted) {
      setState(() {
        _albums.remove(album);
        for (final photo in _photos.where((item) => item.album == album)) {
          photo.album = null;
        }
        if (_albumFilter == album) _albumFilter = null;
      });
    }
  }
}

class _PhotoViewer extends StatefulWidget {
  const _PhotoViewer(
      {required this.photo,
      required this.albums,
      required this.onChanged,
      required this.recallService,
      required this.recallStories,
      required this.recallSuggestionsEnabled,
      required this.onRecallStorySaved,
      required this.onOpenChatWithContext,
      this.contributor});
  final _PhotoItem photo;
  final List<String> albums;
  final VoidCallback onChanged;
  final GentleRecallService recallService;
  final List<RecallStory> recallStories;
  final bool recallSuggestionsEnabled;
  final ValueChanged<RecallStory>? onRecallStorySaved;
  final ValueChanged<GentleRecallContext>? onOpenChatWithContext;
  final String? contributor;
  @override
  State<_PhotoViewer> createState() => _PhotoViewerState();
}

class _PhotoViewerState extends State<_PhotoViewer> {
  Future<void> _tagPerson() async {
    final controller = TextEditingController();
    final value = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
                title: const Text('Name this person'),
                content: TextField(
                    controller: controller,
                    autofocus: true,
                    decoration:
                        const InputDecoration(labelText: 'Verified name')),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Cancel')),
                  FilledButton(
                      onPressed: () =>
                          Navigator.pop(context, controller.text.trim()),
                      child: const Text('Confirm'))
                ]));
    controller.dispose();
    if (value != null && value.isNotEmpty) {
      setState(() {
        widget.photo.people.add(value);
        widget.onChanged();
      });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: Text(widget.photo.name), actions: [
        PopupMenuButton<String>(
            tooltip: 'Photo options',
            onSelected: (value) {
              if (value == 'tag') _tagPerson();
              if (widget.albums.contains(value)) {
                setState(() {
                  widget.photo.album = value;
                  widget.onChanged();
                });
              }
            },
            itemBuilder: (_) => [
                  const PopupMenuItem(
                      value: 'tag', child: Text('Tag a person')),
                  if (widget.albums.isNotEmpty) const PopupMenuDivider(),
                  for (final album in widget.albums)
                    PopupMenuItem(value: album, child: Text('Add to $album'))
                ])
      ]),
      body: ColoredBox(
        color: Colors.white,
        child: Column(children: [
          Expanded(
              child: InteractiveViewer(
                  minScale: 0.7,
                  maxScale: 4,
                  child: Center(
                      child: Image.memory(widget.photo.bytes,
                          fit: BoxFit.contain)))),
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (widget.recallSuggestionsEnabled)
                    GentleRecallCard(
                      contextData: GentleRecallContext(
                        type: RecallContextType.photo,
                        subject: 'this photograph',
                        contentId: widget.photo.name,
                        confirmedDetails: {
                          if (widget.photo.album != null)
                            'Album': widget.photo.album!,
                          if (widget.photo.people.isNotEmpty)
                            'Confirmed people': widget.photo.people.join(', '),
                        },
                        savedStories: widget.recallStories
                            .where((story) =>
                                story.contextType == RecallContextType.photo &&
                                story.contentId == widget.photo.name)
                            .toList(),
                        languageCode:
                            Localizations.localeOf(context).languageCode,
                      ),
                      service: widget.recallService,
                      contributor: widget.contributor,
                      onStorySaved: widget.onRecallStorySaved,
                      onOpenChat: widget.onOpenChatWithContext,
                    ),
                  ListTile(
                    leading: const Icon(Icons.people_outline),
                    title: const Text('People in this photo'),
                    subtitle: Text(widget.photo.people.isEmpty
                        ? 'No verified people tagged'
                        : widget.photo.people.join(', ')),
                    trailing: IconButton(
                      tooltip: 'Tag a person',
                      onPressed: _tagPerson,
                      icon: const Icon(Icons.person_add_alt_1),
                    ),
                  ),
                  if (widget.photo.album != null)
                    ListTile(
                      leading: const Icon(Icons.photo_album_outlined),
                      title: Text(widget.photo.album!),
                    ),
                ],
              ),
            ),
          ),
        ]),
      ));
}
