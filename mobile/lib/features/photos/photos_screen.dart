import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/models/gentle_recall.dart';
import '../../core/services/gentle_recall_service.dart';
import '../../core/services/family_circle_service.dart';
import '../../core/services/photo_library_repository.dart';
import '../memories/memories_screen.dart';
import '../../shared/widgets/gentle_recall_card.dart';

class _PhotoItem {
  _PhotoItem(
      {required this.id,
      required this.name,
      required this.bytes,
      required this.addedAt,
      this.localPath,
      this.storagePath});
  final String id;
  final String name;
  final Uint8List bytes;
  final DateTime addedAt;
  final String? localPath;
  final String? storagePath;
  final Set<String> people = {};
  String? album;
}

class PhotosScreen extends StatefulWidget {
  const PhotosScreen({
    super.key,
    this.syncRevision = 0,
    this.recallService,
    this.recallStories = const [],
    this.storyConflicts = const [],
    this.onStoryConflictResolved,
    this.recallSuggestionsEnabled = true,
    this.contributor,
    this.onRecallStorySaved,
    this.onRecallStoryUpdated,
    this.onRecallStoryDeleted,
    this.onOpenChatWithContext,
  });

  final int syncRevision;
  final GentleRecallService? recallService;
  final List<RecallStory> recallStories;
  final List<RecallStoryConflict> storyConflicts;
  final void Function(RecallStoryConflict, RecallStory)?
      onStoryConflictResolved;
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
  final Map<String, String> _albumIds = {};
  final PhotoLibraryRepository _photoRepository = PhotoLibraryRepository();
  final FamilyCircleService _familyCircleService = FamilyCircleService();
  late final TabController _tabs = TabController(length: 5, vsync: this);
  String? _albumFilter;
  bool _loadingPhotos = true;
  bool _syncConfirmedPeople = false;
  List<PhotoAssetConflict> _photoConflicts = [];

  @override
  void didUpdateWidget(covariant PhotosScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.syncRevision != oldWidget.syncRevision) {
      _loadPhotos();
    }
  }

  @override
  void initState() {
    super.initState();
    _loadPhotos();
  }

  Future<void> _loadPhotos() async {
    final snapshot = await _photoRepository.load();
    final syncConfirmedPeople =
        await _photoRepository.confirmedPeopleSyncEnabled;
    final items = <_PhotoItem>[];
    for (final photo in snapshot.photos) {
      final bytes = await _photoRepository.readBytes(photo);
      if (bytes == null) continue;
      final item = _PhotoItem(
        id: photo.id,
        name: photo.name,
        bytes: bytes,
        addedAt: photo.addedAt,
        localPath: photo.localPath,
        storagePath: photo.storagePath,
      )..people.addAll(photo.people);
      final album = snapshot.albums.where((value) => value.id == photo.albumId);
      if (album.isNotEmpty) item.album = album.first.title;
      items.add(item);
    }
    if (!mounted) return;
    setState(() {
      _photos
        ..clear()
        ..addAll(items);
      _albums
        ..clear()
        ..addAll(snapshot.albums.map((album) => album.title));
      _albumIds
        ..clear()
        ..addEntries(
            snapshot.albums.map((album) => MapEntry(album.title, album.id)));
      _loadingPhotos = false;
      _syncConfirmedPeople = syncConfirmedPeople;
      _photoConflicts = [...snapshot.conflicts];
    });
  }

  Future<void> _savePhotos() async {
    try {
      await _photoRepository.save(_currentSnapshot());
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Saved on this device. Cloud sync will retry later.'),
        ));
      }
    }
  }

  PhotoLibrarySnapshot _currentSnapshot() => PhotoLibrarySnapshot(
        photos: [
          for (final item in _photos)
            PhotoAsset(
              id: item.id,
              name: item.name,
              addedAt: item.addedAt,
              localPath: item.localPath,
              storagePath: item.storagePath,
              albumId: _albumIds[item.album],
              people: item.people.toList(),
            ),
        ],
        albums: [
          for (final title in _albums)
            PhotoAlbum(id: _albumIds[title]!, title: title),
        ],
        conflicts: _photoConflicts,
      );

  Future<void> _importPhotos() async {
    final files = await ImagePicker().pickMultiImage(imageQuality: 88);
    if (files.isEmpty) return;
    final added = <_PhotoItem>[];
    for (final file in files) {
      try {
        final asset = await _photoRepository.addPhoto(
          name: file.name,
          bytes: await file.readAsBytes(),
        );
        added.add(_PhotoItem(
          id: asset.id,
          name: asset.name,
          bytes: await file.readAsBytes(),
          addedAt: asset.addedAt,
          localPath: asset.localPath,
          storagePath: asset.storagePath,
        ));
      } catch (_) {
        // Keep the rest of a multi-photo import available if one item fails.
      }
    }
    if (!mounted) return;
    setState(() => _photos.addAll(added));
    await _savePhotos();
  }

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
      final album = await _photoRepository.createAlbum(value);
      _albumIds[value] = album.id;
      await _savePhotos();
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
            IconButton(
                tooltip: 'Import photos',
                onPressed: _importPhotos,
                icon: const Icon(Icons.add_photo_alternate_outlined)),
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
            conflicts: widget.storyConflicts,
            onConflictResolved: widget.onStoryConflictResolved,
            onStorySaved: widget.onRecallStorySaved,
            onStoryUpdated: widget.onRecallStoryUpdated,
            onStoryDeleted: widget.onRecallStoryDeleted,
            recallService: _recallService,
            recallSuggestionsEnabled: widget.recallSuggestionsEnabled,
            contributor: widget.contributor,
          )
        ])),
      ]);

  Widget _gallery() => _loadingPhotos
      ? const Center(child: CircularProgressIndicator())
      : _photos.isEmpty
          ? _empty(
              'Your photo collection',
              'Import photos you choose. Signed-in photos sync privately across your devices.',
              Icons.photo_library_outlined,
              _importPhotos)
          : Column(children: [
              for (final conflict in _photoConflicts)
                Card(
                  margin: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                  color: Theme.of(context).colorScheme.tertiaryContainer,
                  child: ListTile(
                    leading: const Icon(Icons.sync_problem_outlined),
                    title:
                        const Text('Photo details changed on multiple devices'),
                    subtitle: Text(conflict.local.name),
                    trailing: TextButton(
                      onPressed: () => _reviewPhotoConflict(conflict),
                      child: const Text('Review'),
                    ),
                  ),
                ),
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
                      gridDelegate:
                          const SliverGridDelegateWithMaxCrossAxisExtent(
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

  Future<void> _reviewPhotoConflict(PhotoAssetConflict conflict) async {
    final keepLocal = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Choose photo details'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('These details changed on more than one device.'),
          const SizedBox(height: 12),
          for (final item in [conflict.local, conflict.remote])
            Card(
              child: ListTile(
                title: Text(item.name),
                subtitle: Text(item.people.isEmpty
                    ? 'No confirmed people'
                    : item.people.join(', ')),
              ),
            ),
        ]),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Decide later')),
          TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Keep this device')),
          FilledButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Keep other device')),
        ],
      ),
    );
    if (keepLocal == null || !mounted) return;
    final selected = keepLocal ? conflict.local : conflict.remote;
    final index = _photos.indexWhere((item) => item.id == selected.id);
    if (index < 0) return;
    final old = _photos[index];
    Uint8List? bytes;
    if (!keepLocal) {
      bytes = await _photoRepository.downloadRemoteBytes(selected);
      if (bytes == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text('Could not load the other device photo.')));
        }
        return;
      }
    }
    final albumMatches = _albumIds.entries
        .where((entry) => entry.value == selected.albumId)
        .map((entry) => entry.key)
        .toList();
    setState(() {
      _photos[index] = _PhotoItem(
        id: selected.id,
        name: selected.name,
        bytes: bytes ?? old.bytes,
        addedAt: selected.addedAt,
        localPath: selected.localPath,
        storagePath: selected.storagePath,
      )
        ..people.addAll(selected.people)
        ..album = albumMatches.isEmpty ? null : albumMatches.first;
      _photoConflicts.removeWhere((item) => item.id == conflict.id);
    });
    await _savePhotos();
  }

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
    return Column(children: [
      SwitchListTile(
        title: const Text('Sync confirmed identities across devices'),
        subtitle: const Text('Only names you add yourself are included.'),
        value: _syncConfirmedPeople,
        onChanged: (enabled) async {
          setState(() => _syncConfirmedPeople = enabled);
          try {
            await _photoRepository.setConfirmedPeopleSyncEnabled(
                enabled, _currentSnapshot());
          } catch (_) {
            if (mounted) setState(() => _syncConfirmedPeople = !enabled);
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                  content: Text('Could not update identity sync settings.')));
            }
          }
        },
      ),
      Expanded(
        child: names.isEmpty
            ? const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('People you identify in photos will appear here.',
                      textAlign: TextAlign.center),
                ),
              )
            : ListView(padding: const EdgeInsets.all(16), children: [
                for (final name in names)
                  Card(
                      child: ListTile(
                          leading: const CircleAvatar(
                              child: Icon(Icons.person_outline)),
                          title: Text(name),
                          subtitle: Text(
                              '${_photos.where((photo) => photo.people.contains(name)).length} tagged photos'),
                          onTap: () => _showPerson(name)))
              ]),
      ),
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
            onShare: () => _sharePhoto(photo),
            onChanged: () {
              if (mounted) setState(() {});
              _savePhotos();
            })));
    if (mounted) setState(() {});
  }

  Future<void> _sharePhoto(_PhotoItem photo) async {
    try {
      final circles = await _familyCircleService.load();
      if (!mounted) return;
      if (circles.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Create or join a Family Circle before sharing.')));
        return;
      }
      final circle = await showDialog<FamilyCircleMembership>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Share a copy of this photo'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text(
                'Members of the selected circle will be able to view this copy. Your private photo stays in your gallery.'),
            const SizedBox(height: 12),
            for (final item in circles)
              ListTile(
                  title: Text(item.name),
                  onTap: () => Navigator.pop(context, item)),
          ]),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'))
          ],
        ),
      );
      if (!mounted || circle == null) return;
      final confirm = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Confirm photo sharing'),
          content: Text('Share “${photo.name}” with ${circle.name}?'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel')),
            FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Share copy')),
          ],
        ),
      );
      if (!mounted || confirm != true) return;
      final lowerName = photo.name.toLowerCase();
      final contentType = lowerName.endsWith('.png')
          ? 'image/png'
          : lowerName.endsWith('.webp')
              ? 'image/webp'
              : lowerName.endsWith('.heic')
                  ? 'image/heic'
                  : 'image/jpeg';
      await _familyCircleService.sharePhoto(
        circleId: circle.circleId,
        sourcePhotoId: photo.id,
        title: photo.name,
        bytes: photo.bytes,
        contentType: contentType,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Photo shared with ${circle.name}.')));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text(
                'Could not share this photo. Check your connection and try again.')));
      }
    }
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
        final albumId = _albumIds.remove(oldName);
        if (albumId != null) _albumIds[next] = albumId;
        for (final photo in _photos.where((item) => item.album == oldName)) {
          photo.album = next;
        }
        if (_albumFilter == oldName) _albumFilter = next;
      });
      await _savePhotos();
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
        final albumId = _albumIds.remove(album);
        if (albumId != null) _photoRepository.deleteAlbum(albumId);
        _albums.remove(album);
        for (final photo in _photos.where((item) => item.album == album)) {
          photo.album = null;
        }
        if (_albumFilter == album) _albumFilter = null;
      });
      await _savePhotos();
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
      required this.onShare,
      this.contributor});
  final _PhotoItem photo;
  final List<String> albums;
  final VoidCallback onChanged;
  final GentleRecallService recallService;
  final List<RecallStory> recallStories;
  final bool recallSuggestionsEnabled;
  final ValueChanged<RecallStory>? onRecallStorySaved;
  final ValueChanged<GentleRecallContext>? onOpenChatWithContext;
  final VoidCallback onShare;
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
        IconButton(
          tooltip: 'Share with Family Circle',
          onPressed: widget.onShare,
          icon: const Icon(Icons.group_add_outlined),
        ),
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
