import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:video_player/video_player.dart';

import '../../core/localization/app_strings.dart';
import '../../core/models/gentle_recall.dart';
import '../../core/models/everyday_records.dart';
import '../../core/services/gentle_recall_service.dart';
import '../../core/services/family_circle_service.dart';
import '../../core/services/photo_library_repository.dart';
import '../../core/services/device_gallery_indexer.dart';
import '../../core/services/face_grouping_service.dart';
import '../../core/services/active_recall_prompt_manager.dart';
import '../../core/data/supabase_runtime.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/memory_engagement_modal.dart';

class _PhotoItem {
  _PhotoItem({
    required this.id,
    required this.name,
    required this.bytes,
    required this.addedAt,
    this.localPath,
    this.storagePath,
    this.mediaType = 'image',
    this.isFavorite = false,
    this.capturedAt,
    this.sourceAssetId,
  });
  final String id;
  final String name;
  final Uint8List bytes;
  final DateTime addedAt;
  final String? localPath;
  final String? storagePath;
  final String mediaType;
  bool isFavorite;
  final DateTime? capturedAt;
  final String? sourceAssetId;
  final Set<String> people = {};
  final Set<String> albums = {};
  String? album;
}

class PhotosScreen extends StatefulWidget {
  const PhotosScreen({
    super.key,
    this.repository,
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
    this.contacts = const [],
    this.onContactsChanged,
    this.onSpeechCapture,
  });

  final int syncRevision;
  final PhotoLibraryRepository? repository;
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
  final List<ContactRecord> contacts;
  final ValueChanged<List<ContactRecord>>? onContactsChanged;
  final Future<void> Function(ValueChanged<String> onResult)? onSpeechCapture;

  @override
  State<PhotosScreen> createState() => _PhotosScreenState();
}

class _PhotosScreenState extends State<PhotosScreen>
    with WidgetsBindingObserver {
  late final GentleRecallService _recallService =
      widget.recallService ?? GentleRecallService();
  final List<_PhotoItem> _photos = [];
  final List<String> _albums = [];
  final Map<String, String> _albumIds = {};
  final Map<String, PhotoAlbum> _albumDetails = {};
  late final PhotoLibraryRepository _photoRepository =
      widget.repository ?? PhotoLibraryRepository();
  final DeviceGalleryIndexer _deviceGalleryIndexer = DeviceGalleryIndexer();
  final FaceGroupingService _faceGroupingService = FaceGroupingService();
  final FamilyCircleService _familyCircleService = FamilyCircleService();
  String? _albumFilter;
  final GlobalKey _allPhotosKey = GlobalKey();
  String _searchQuery = '';
  String _mediaFilter = 'all';
  bool _favoritesOnly = false;
  bool _loadingPhotos = true;
  List<PhotoAssetConflict> _photoConflicts = [];
  bool _faceGroupingEnabled = false;
  bool _syncingDeviceLibrary = false;
  bool _deviceRefreshQueued = false;
  Timer? _deviceRefreshDebounce;
  List<FaceGroupRecord> _faceGroups = [];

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
    WidgetsBinding.instance.addObserver(this);
    if (DeviceGalleryIndexer.supportsDeviceLibrary) {
      PhotoManager.addChangeCallback(_onDeviceLibraryChanged);
    }
    _loadPhotos();
  }

  Future<void> _loadPhotos() async {
    final snapshot = await _photoRepository.load();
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
        mediaType: photo.mediaType,
        isFavorite: photo.isFavorite,
        capturedAt: photo.capturedAt,
        sourceAssetId: photo.sourceAssetId,
      )..people.addAll(photo.people);
      final membershipIds = photo.albumIds.isNotEmpty
          ? photo.albumIds
          : [if (photo.albumId != null) photo.albumId!];
      for (final album in snapshot.albums.where(
        (value) => membershipIds.contains(value.id),
      )) {
        item.albums.add(album.title);
      }
      item.album = item.albums.firstOrNull;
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
          snapshot.albums.map((album) => MapEntry(album.title, album.id)),
        );
      _albumDetails
        ..clear()
        ..addEntries(
          snapshot.albums.map((album) => MapEntry(album.title, album)),
        );
      _loadingPhotos = false;
      _photoConflicts = [...snapshot.conflicts];
    });
    await _refreshFaceGroups();
    await _refreshDeviceGallery();
  }

  void _onDeviceLibraryChanged(MethodCall _) {
    _deviceRefreshDebounce?.cancel();
    _deviceRefreshDebounce = Timer(const Duration(milliseconds: 450), () {
      if (mounted) unawaited(_refreshDeviceGallery());
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_refreshDeviceGallery());
    }
  }

  Future<void> _refreshDeviceGallery() async {
    if (!DeviceGalleryIndexer.supportsDeviceLibrary ||
        !await _deviceGalleryIndexer.hasAccess()) {
      return;
    }
    if (_syncingDeviceLibrary) {
      _deviceRefreshQueued = true;
      return;
    }
    _syncingDeviceLibrary = true;
    try {
      await PhotoManager.startChangeNotify();
      final count = await _deviceGalleryIndexer.assetCount();
      final pages = (count / 60).ceil();
      final assets = <DeviceGalleryItem>[];
      for (var page = 0; page < pages; page++) {
        assets.addAll(await _deviceGalleryIndexer.loadPage(page: page));
      }
      if (!mounted) return;
      final existingBySourceId = {
        for (final photo in _photos)
          if (photo.sourceAssetId != null) photo.sourceAssetId!: photo,
      };
      final devicePhotos = assets.map((asset) {
        final existing = existingBySourceId[asset.assetId];
        return _PhotoItem(
            id: 'device:${asset.assetId}',
            name: asset.title,
            bytes: asset.thumbnail,
            addedAt: asset.createdAt,
            capturedAt: asset.createdAt,
            sourceAssetId: asset.assetId,
            mediaType: asset.mediaType,
            isFavorite: existing?.isFavorite ?? false,
          )
          ..people.addAll(existing?.people ?? const {})
          ..albums.addAll(existing?.albums ?? const {})
          ..album = existing?.album;
      }).toList();
      final importedPhotos = _photos
          .where((photo) => photo.sourceAssetId == null)
          .toList();
      setState(() {
        _photos
          ..clear()
          ..addAll(devicePhotos)
          ..addAll(importedPhotos);
      });
    } catch (_) {
      // Keep already loaded items visible if the device library refresh fails.
    } finally {
      _syncingDeviceLibrary = false;
      if (mounted && _deviceRefreshQueued) {
        _deviceRefreshQueued = false;
        unawaited(_refreshDeviceGallery());
      }
    }
  }

  Future<void> _savePhotos() async {
    try {
      await _photoRepository.save(_currentSnapshot());
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not save your Gallery changes on this device.',
            ),
          ),
        );
      }
    }
  }

  String get _faceOwnerId =>
      SupabaseRuntime.client?.auth.currentUser?.id ?? 'local';

  Future<void> _refreshFaceGroups() async {
    var enabled = false;
    var groups = const <FaceGroupRecord>[];
    try {
      enabled = !kIsWeb && await _faceGroupingService.isEnabled(_faceOwnerId);
      if (enabled) groups = await _faceGroupingService.groups(_faceOwnerId);
    } catch (_) {
      enabled = false;
      groups = const [];
    }
    if (!mounted) return;
    setState(() {
      _faceGroupingEnabled = enabled;
      _faceGroups = groups;
    });
  }

  Future<void> _enableFaceGrouping() async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Turn on on-device face grouping?'),
        content: const Text(
          'Smara will detect faces and create private face-match vectors on this device to group photos. This processes biometric data. Face vectors and names stay in this account’s encrypted local storage and are not uploaded. The face model may download once; only model files leave the device, never your photos. You can turn grouping off and clear its data at any time.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Not now'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Turn on'),
          ),
        ],
      ),
    );
    if (accepted != true) return;
    await _faceGroupingService.enable(_faceOwnerId);
    await _refreshFaceGroups();
    await _scanFaceGroups();
  }

  Future<void> _scanFaceGroups() async {
    if (!_faceGroupingEnabled &&
        !await _faceGroupingService.isEnabled(_faceOwnerId)) {
      return;
    }
    if (kIsWeb) return;
    try {
      for (final photo in _photos.where((item) => item.mediaType == 'image')) {
        await _faceGroupingService.analyzePhoto(
          ownerId: _faceOwnerId,
          photoId: photo.id,
          bytes: photo.bytes,
        );
      }
      await _refreshFaceGroups();
      var tagsChanged = false;
      for (final group in _faceGroups.where(
        (value) => value.displayName != null,
      )) {
        for (final photo in _photos.where(
          (item) => group.photoIds.contains(item.id),
        )) {
          tagsChanged = photo.people.add(group.displayName!) || tagsChanged;
        }
      }
      if (tagsChanged) await _savePhotos();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'On-device face grouping could not start. Your Gallery is still available.',
            ),
          ),
        );
      }
    }
  }

  Future<void> _identifyFaceGroup(FaceGroupRecord group) async {
    final name = TextEditingController(text: group.displayName ?? '');
    final relationship = TextEditingController(text: group.relationship ?? '');
    final sample = _photos
        .where((photo) => group.photoIds.contains(photo.id))
        .firstOrNull;
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Who is this person?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              radius: 48,
              backgroundImage: sample == null
                  ? null
                  : MemoryImage(sample.bytes),
              child: sample == null ? const Icon(Icons.person_outline) : null,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: name,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Enter their name'),
            ),
            TextField(
              controller: relationship,
              decoration: const InputDecoration(
                labelText: 'Relationship (optional)',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('I will answer later'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (saved == true && name.text.trim().isNotEmpty && mounted) {
      await _faceGroupingService.identify(
        ownerId: _faceOwnerId,
        groupId: group.id,
        name: name.text,
        relationship: relationship.text,
      );
      setState(() {
        for (final photo in _photos.where(
          (item) => group.photoIds.contains(item.id),
        )) {
          photo.people.add(name.text.trim());
        }
      });
      await _savePhotos();
      await _refreshFaceGroups();
    } else {
      await _faceGroupingService.defer(
        ownerId: _faceOwnerId,
        groupId: group.id,
      );
    }
    name.dispose();
    relationship.dispose();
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
          mediaType: item.mediaType,
          isFavorite: item.isFavorite,
          capturedAt: item.capturedAt,
          sourceAssetId: item.sourceAssetId,
          albumId: _albumIds[item.album],
          albumIds: item.albums
              .map((title) => _albumIds[title])
              .whereType<String>()
              .toList(),
          people: item.people.toList(),
        ),
    ],
    albums: [
      for (final title in _albums)
        _albumDetails[title] ?? PhotoAlbum(id: _albumIds[title]!, title: title),
    ],
    conflicts: _photoConflicts,
  );

  @override
  void dispose() {
    _deviceRefreshDebounce?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    if (DeviceGalleryIndexer.supportsDeviceLibrary) {
      PhotoManager.removeChangeCallback(_onDeviceLibraryChanged);
    }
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
          decoration: const InputDecoration(labelText: 'Album name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Create'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (value != null &&
        value.isNotEmpty &&
        !_albums.contains(value) &&
        mounted) {
      setState(() => _albums.add(value));
      final album = await _photoRepository.createAlbum(value);
      _albumIds[value] = album.id;
      _albumDetails[value] = album;
      await _savePhotos();
    }
  }

  List<_PhotoItem> get _filteredPhotos =>
      _photos
          .where(
            (photo) => switch (_albumFilter) {
              null => true,
              'Best Moments' => photo.isFavorite,
              final value when value.startsWith('year:') =>
                photo.capturedAt?.year == int.tryParse(value.substring(5)),
              final value when value.startsWith('person:') =>
                photo.people.contains(value.substring(7)),
              final value => photo.albums.contains(value),
            },
          )
          .where(
            (photo) => _mediaFilter == 'all' || photo.mediaType == _mediaFilter,
          )
          .where((photo) => !_favoritesOnly || photo.isFavorite)
          .where((photo) {
            final query = _searchQuery.trim().toLowerCase();
            if (query.isEmpty) return true;
            final date = photo.capturedAt?.toIso8601String() ?? '';
            return photo.name.toLowerCase().contains(query) ||
                photo.people.any(
                  (name) => name.toLowerCase().contains(query),
                ) ||
                photo.albums.any(
                  (name) => name.toLowerCase().contains(query),
                ) ||
                date.contains(query);
          })
          .toList()
        ..sort((a, b) {
          if (a.capturedAt == null && b.capturedAt != null) return 1;
          if (a.capturedAt != null && b.capturedAt == null) return -1;
          return (b.capturedAt ?? b.addedAt).compareTo(
            a.capturedAt ?? a.addedAt,
          );
        });

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(22, 20, 22, 0),
        child: Row(
          children: [
            Expanded(
              child: Text(
                AppStrings.of(context).get('photos'),
                style: Theme.of(context).textTheme.headlineMedium,
              ),
            ),
            IconButton(
              tooltip: 'Search Gallery',
              onPressed: _scrollToAllPhotos,
              icon: const Icon(Icons.search),
            ),
            IconButton(
              tooltip: 'Create album',
              onPressed: _createAlbum,
              icon: const Icon(Icons.create_new_folder_outlined),
            ),
          ],
        ),
      ),
      Expanded(child: _gallery()),
    ],
  );

  Widget _gallery() => _galleryContent();

  Widget _galleryContent() {
    if (_loadingPhotos) return const Center(child: CircularProgressIndicator());
    return CustomScrollView(
      slivers: [
        if (!DeviceGalleryIndexer.supportsDeviceLibrary)
          const SliverToBoxAdapter(
            child: Card(
              margin: EdgeInsets.fromLTRB(18, 16, 18, 0),
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'To view photos and videos stored on your phone, open Smara on that phone and sign in to your account there. Allow Gallery access when prompted. A desktop or browser sign-in cannot read your phone’s local Gallery.',
                ),
              ),
            ),
          ),
        for (final conflict in _photoConflicts)
          SliverToBoxAdapter(
            child: Card(
              margin: const EdgeInsets.fromLTRB(18, 10, 18, 0),
              color: Theme.of(context).colorScheme.tertiaryContainer,
              child: ListTile(
                leading: const Icon(Icons.sync_problem_outlined),
                title: const Text('Photo details changed on multiple devices'),
                subtitle: Text(conflict.local.name),
                trailing: TextButton(
                  onPressed: () => _reviewPhotoConflict(conflict),
                  child: const Text('Review'),
                ),
              ),
            ),
          ),
        SliverToBoxAdapter(child: _peopleSection()),
        SliverToBoxAdapter(child: _albumsSection()),
        SliverToBoxAdapter(
          key: _allPhotosKey,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'All Photos & Videos',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    if (_albumFilter != null)
                      TextButton(
                        onPressed: () => setState(() => _albumFilter = null),
                        child: const Text('Clear filter'),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  decoration: const InputDecoration(
                    labelText: 'Search photos, people, albums, or dates',
                    prefixIcon: Icon(Icons.search),
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  onChanged: (value) => setState(() => _searchQuery = value),
                ),
                SizedBox(
                  height: 48,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      for (final entry in const [
                        ('all', 'All media'),
                        ('image', 'Photos'),
                        ('video', 'Videos'),
                      ])
                        Padding(
                          padding: const EdgeInsets.all(4),
                          child: ChoiceChip(
                            label: Text(entry.$2),
                            selected: _mediaFilter == entry.$1,
                            onSelected: (_) =>
                                setState(() => _mediaFilter = entry.$1),
                          ),
                        ),
                      Padding(
                        padding: const EdgeInsets.all(4),
                        child: FilterChip(
                          label: const Text('Favourites'),
                          selected: _favoritesOnly,
                          onSelected: (selected) =>
                              setState(() => _favoritesOnly = selected),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        if (_filteredPhotos.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                _photos.isEmpty
                    ? 'Choose items to start your Gallery.'
                    : 'No items match this view.',
                textAlign: TextAlign.center,
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 190,
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
              ),
              delegate: SliverChildBuilderDelegate((context, index) {
                final photo = _filteredPhotos[index];
                return Semantics(
                  label:
                      '${photo.mediaType == 'video' ? 'Video' : 'Photo'}: ${photo.name}${photo.isFavorite ? ', favourite' : ''}',
                  button: true,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => _openViewer(photo),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          if (photo.mediaType == 'video')
                            const ColoredBox(
                              color: Color(0xffe8ded5),
                              child: Center(
                                child: Icon(Icons.videocam_outlined, size: 42),
                              ),
                            )
                          else
                            Image.memory(photo.bytes, fit: BoxFit.cover),
                          if (photo.mediaType == 'video')
                            const Positioned(
                              left: 8,
                              bottom: 8,
                              child: Icon(
                                Icons.play_circle_fill,
                                color: Colors.white,
                                size: 30,
                              ),
                            ),
                          if (photo.isFavorite)
                            const Positioned(
                              right: 8,
                              top: 8,
                              child: Icon(
                                Icons.favorite,
                                color: Colors.redAccent,
                              ),
                            ),
                          if (photo.capturedAt != null)
                            Positioned(
                              left: 6,
                              bottom: photo.mediaType == 'video' ? 42 : 6,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: .62),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 3,
                                  ),
                                  child: Text(
                                    '${photo.capturedAt!.day}/${photo.capturedAt!.month}/${photo.capturedAt!.year}',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                );
              }, childCount: _filteredPhotos.length),
            ),
          ),
      ],
    );
  }

  Widget _peopleSection() {
    final actionStyle = OutlinedButton.styleFrom(
      foregroundColor: AppTheme.ink,
      minimumSize: const Size(0, 48),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      side: const BorderSide(color: AppTheme.cardBorder),
      shape: const StadiumBorder(),
    );
    final names = <String>{
      ..._photos.expand((photo) => photo.people),
      ..._faceGroups.map((group) => group.displayName).whereType<String>(),
    }.toList()..sort();
    final unidentified = _faceGroups
        .where(
          (group) =>
              group.displayName == null &&
              group.photoIds.length >= 2 &&
              (group.deferredUntil == null ||
                  group.deferredUntil!.isBefore(DateTime.now().toUtc())),
        )
        .toList();
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('People', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 10),
          if (names.isEmpty)
            Text(
              _faceGroupingEnabled
                  ? 'Smara groups recurring faces on this device. You choose the names and relationships.'
                  : 'People you name in a photo appear here. On-device face grouping is optional.',
            ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              if (!kIsWeb && !_faceGroupingEnabled)
                OutlinedButton.icon(
                  onPressed: _enableFaceGrouping,
                  style: actionStyle,
                  icon: const Icon(Icons.face_retouching_natural_outlined),
                  label: const Text('Turn on face grouping'),
                )
              else ...[
                OutlinedButton.icon(
                  onPressed: _scanFaceGroups,
                  style: actionStyle,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Update face groups'),
                ),
                OutlinedButton.icon(
                  onPressed: () async {
                    await _faceGroupingService.disableAndClear(_faceOwnerId);
                    await _refreshFaceGroups();
                  },
                  style: actionStyle,
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Turn off and clear'),
                ),
              ],
              OutlinedButton.icon(
                onPressed: _showIdentificationDemo,
                style: actionStyle,
                icon: const Icon(Icons.visibility_outlined),
                label: const Text('Try identification demo'),
              ),
            ],
          ),
          if (names.isNotEmpty)
            SizedBox(
              height: 116,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (final name in names)
                    Builder(
                      builder: (context) {
                        final photo = _photos
                            .where(
                              (item) =>
                                  item.people.contains(name) &&
                                  item.mediaType == 'image',
                            )
                            .firstOrNull;
                        final relationship = _faceGroups
                            .where((group) => group.displayName == name)
                            .firstOrNull
                            ?.relationship;
                        return SizedBox(
                          width: 92,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () => _selectAlbum('person:$name'),
                            onLongPress: () => _showPerson(name),
                            child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: Column(
                                children: [
                                  CircleAvatar(
                                    radius: 31,
                                    backgroundImage: photo == null
                                        ? null
                                        : MemoryImage(photo.bytes),
                                    child: photo == null
                                        ? const Icon(Icons.person_outline)
                                        : null,
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  if (relationship != null)
                                    Text(
                                      relationship,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(
                                        context,
                                      ).textTheme.labelSmall,
                                    ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                ],
              ),
            ),
          if (unidentified.isNotEmpty)
            SizedBox(
              height: 104,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (final group in unidentified)
                    Builder(
                      builder: (context) {
                        final sample = _photos
                            .where((photo) => group.photoIds.contains(photo.id))
                            .firstOrNull;
                        return SizedBox(
                          width: 104,
                          child: InkWell(
                            onTap: () => _identifyFaceGroup(group),
                            child: Column(
                              children: [
                                CircleAvatar(
                                  radius: 31,
                                  backgroundImage: sample == null
                                      ? null
                                      : MemoryImage(sample.bytes),
                                  child: sample == null
                                      ? const Icon(Icons.person_outline)
                                      : null,
                                ),
                                const SizedBox(height: 6),
                                const Text(
                                  'Unidentified',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _albumsSection() {
    final favorites = _photos.where((photo) => photo.isFavorite).toList();
    final years =
        _photos
            .map((photo) => photo.capturedAt?.year)
            .whereType<int>()
            .toSet()
            .toList()
          ..sort((a, b) => b.compareTo(a));
    final entries =
        <
          (
            String title,
            String filter,
            String? coverId,
            int count,
            IconData icon,
          )
        >[
          (
            'Best Moments',
            'Best Moments',
            favorites.firstOrNull?.id,
            favorites.length,
            Icons.auto_awesome_outlined,
          ),
          for (final title in _albums)
            (
              title,
              title,
              _albumDetails[title]?.coverPhotoId,
              _photos.where((photo) => photo.albums.contains(title)).length,
              Icons.photo_album_outlined,
            ),
          for (final year in years)
            (
              '$year',
              'year:$year',
              _photos
                  .where(
                    (photo) =>
                        photo.capturedAt?.year == year &&
                        photo.mediaType == 'image',
                  )
                  .firstOrNull
                  ?.id,
              _photos.where((photo) => photo.capturedAt?.year == year).length,
              Icons.calendar_month_outlined,
            ),
          for (final group in _faceGroups.where(
            (value) => value.displayName != null && value.photoIds.length >= 3,
          ))
            (
              'Memories with ${group.displayName}',
              'person:${group.displayName}',
              group.photoIds.firstOrNull,
              group.photoIds.length,
              Icons.people_outline,
            ),
        ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'My Albums',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              TextButton.icon(
                onPressed: _createAlbum,
                icon: const Icon(Icons.add),
                label: const Text('Create'),
              ),
            ],
          ),
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Text(
              'Best Moments follows your favourites. Favourite a photo to add it.',
            ),
          ),
          LayoutBuilder(
            builder: (context, constraints) {
              final gridWidth = (constraints.maxWidth + 4)
                  .clamp(0.0, 332.0)
                  .toDouble();
              return Align(
                alignment: Alignment.centerLeft,
                child: SizedBox(
                  width: gridWidth,
                  child: GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: entries.length + 1,
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 8,
                          childAspectRatio: .7,
                        ),
                    itemBuilder: (context, index) {
                      if (index == entries.length) {
                        return InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: _createAlbum,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              AspectRatio(
                                aspectRatio: 1,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.surfaceContainerHighest,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: Theme.of(context).dividerColor,
                                    ),
                                  ),
                                  child: const Center(
                                    child: Icon(Icons.add, size: 30),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 4),
                              const Text(
                                'Create Album',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        );
                      }
                      final entry = entries[index];
                      final photo = _photos
                          .where((item) => item.id == entry.$3)
                          .firstOrNull;
                      return InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => _selectAlbum(entry.$2),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            AspectRatio(
                              aspectRatio: 1,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(14),
                                child: photo == null
                                    ? ColoredBox(
                                        color: Theme.of(
                                          context,
                                        ).colorScheme.surfaceContainerHighest,
                                        child: Center(
                                          child: Icon(entry.$5, size: 30),
                                        ),
                                      )
                                    : photo.mediaType == 'video'
                                    ? const ColoredBox(
                                        color: Color(0xffe8ded5),
                                        child: Center(
                                          child: Icon(
                                            Icons.play_circle_outline,
                                            size: 34,
                                          ),
                                        ),
                                      )
                                    : Image.memory(
                                        photo.bytes,
                                        fit: BoxFit.cover,
                                      ),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    entry.$1,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                if (_albums.contains(entry.$1))
                                  PopupMenuButton<String>(
                                    padding: EdgeInsets.zero,
                                    iconSize: 19,
                                    tooltip: 'Album options',
                                    onSelected: (action) {
                                      if (action == 'rename') {
                                        _renameAlbum(entry.$1);
                                      }
                                      if (action == 'details') {
                                        _editAlbum(entry.$1);
                                      }
                                      if (action == 'cover') {
                                        _chooseAlbumCover(entry.$1);
                                      }
                                      if (action == 'favorite') {
                                        _toggleAlbumFavorite(entry.$1);
                                      }
                                      if (action == 'delete') {
                                        _deleteAlbum(entry.$1);
                                      }
                                    },
                                    itemBuilder: (_) => const [
                                      PopupMenuItem(
                                        value: 'rename',
                                        child: Text('Rename'),
                                      ),
                                      PopupMenuItem(
                                        value: 'details',
                                        child: Text('Edit description'),
                                      ),
                                      PopupMenuItem(
                                        value: 'cover',
                                        child: Text('Choose cover'),
                                      ),
                                      PopupMenuItem(
                                        value: 'favorite',
                                        child: Text('Toggle favourite'),
                                      ),
                                      PopupMenuItem(
                                        value: 'delete',
                                        child: Text('Delete album'),
                                      ),
                                    ],
                                  ),
                              ],
                            ),
                            Text(
                              '${entry.$4} items',
                              maxLines: 1,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Future<void> _showIdentificationDemo() async {
    final nameController = TextEditingController();
    final relationshipController = TextEditingController();
    var step = 0;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => Dialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 20,
            vertical: 24,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 92,
                    height: 92,
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.secondaryContainer,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.person_outline,
                      size: 44,
                      color: Theme.of(context).colorScheme.onSecondaryContainer,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    step == 0
                        ? 'Who is this person?'
                        : 'How is ${nameController.text.trim()} related to you?',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Interactive identification demonstration. No actual facial recognition, biometric processing, or speech recording occurs.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 16),
                  if (step == 0)
                    TextField(
                      controller: nameController,
                      autofocus: true,
                      decoration: const InputDecoration(
                        labelText: 'Enter their name',
                        border: OutlineInputBorder(),
                        suffixIcon: Tooltip(
                          message: 'Speech is disabled in this demonstration',
                          child: Icon(Icons.mic_off_outlined),
                        ),
                      ),
                    )
                  else
                    TextField(
                      controller: relationshipController,
                      decoration: const InputDecoration(
                        labelText: 'Relationship (optional)',
                        hintText: 'For example, daughter or friend',
                        border: OutlineInputBorder(),
                        suffixIcon: Tooltip(
                          message: 'Speech is disabled in this demonstration',
                          child: Icon(Icons.mic_off_outlined),
                        ),
                      ),
                    ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () {
                        if (step == 0) {
                          if (nameController.text.trim().isEmpty) return;
                          setDialogState(() => step = 1);
                        } else {
                          Navigator.of(dialogContext).pop();
                          ScaffoldMessenger.of(this.context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Demonstration complete. Nothing was saved.',
                              ),
                            ),
                          );
                        }
                      },
                      child: Text(step == 0 ? 'Continue' : 'Save demo'),
                    ),
                  ),
                  if (step == 1)
                    TextButton(
                      onPressed: () => setDialogState(() => step = 0),
                      child: const Text('Back'),
                    ),
                  TextButton(
                    onPressed: () => Navigator.of(dialogContext).pop(),
                    child: const Text('I will answer later'),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Demo only · Answers are not stored',
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    nameController.dispose();
    relationshipController.dispose();
  }

  void _selectAlbum(String filter) {
    setState(() => _albumFilter = filter);
    _scrollToAllPhotos();
  }

  void _scrollToAllPhotos() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _allPhotosKey.currentContext;
      if (target != null) {
        Scrollable.ensureVisible(
          target,
          duration: const Duration(milliseconds: 240),
        );
      }
    });
  }

  Future<void> _reviewPhotoConflict(PhotoAssetConflict conflict) async {
    final keepLocal = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Choose photo details'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('These details changed on more than one device.'),
            const SizedBox(height: 12),
            for (final item in [conflict.local, conflict.remote])
              Card(
                child: ListTile(
                  title: Text(item.name),
                  subtitle: Text(
                    item.people.isEmpty
                        ? 'No confirmed people'
                        : item.people.join(', '),
                  ),
                ),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Decide later'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Keep this device'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep other device'),
          ),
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
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Could not load the other device photo.'),
            ),
          );
        }
        return;
      }
    }
    final membershipIds = selected.albumIds.isNotEmpty
        ? selected.albumIds
        : [if (selected.albumId != null) selected.albumId!];
    final albumMatches = _albumIds.entries
        .where((entry) => membershipIds.contains(entry.value))
        .map((entry) => entry.key)
        .toList();
    setState(() {
      _photos[index] =
          _PhotoItem(
              id: selected.id,
              name: selected.name,
              bytes: bytes ?? old.bytes,
              addedAt: selected.addedAt,
              localPath: selected.localPath,
              storagePath: selected.storagePath,
              mediaType: selected.mediaType,
              isFavorite: selected.isFavorite,
              capturedAt: selected.capturedAt,
              sourceAssetId: selected.sourceAssetId,
            )
            ..people.addAll(selected.people)
            ..albums.addAll(albumMatches)
            ..album = albumMatches.firstOrNull;
      _photoConflicts.removeWhere((item) => item.id == conflict.id);
    });
    await _savePhotos();
  }

  Future<void> _openViewer(_PhotoItem photo) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _PhotoViewer(
          photo: photo,
          albums: _albums,
          recallService: _recallService,
          recallStories: widget.recallStories,
          recallSuggestionsEnabled: widget.recallSuggestionsEnabled,
          contributor: widget.contributor,
          onRecallStorySaved: widget.onRecallStorySaved,
          onOpenChatWithContext: widget.onOpenChatWithContext,
          onSpeechCapture: widget.onSpeechCapture,
          onShare: () => _sharePhoto(photo),
          onDelete: () => _removePhoto(photo),
          onOpenDeviceVideo: _deviceGalleryIndexer.videoController,
          onChanged: () {
            if (mounted) setState(() {});
            _savePhotos();
          },
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> _removePhoto(_PhotoItem photo) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove from Smara?'),
        content: const Text(
          'This removes the imported copy from your Smara library. The original on your device will not be deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    try {
      await _photoRepository.removePhoto(
        PhotoAsset(
          id: photo.id,
          name: photo.name,
          addedAt: photo.addedAt,
          localPath: photo.localPath,
          storagePath: photo.storagePath,
          mediaType: photo.mediaType,
        ),
      );
      if (!mounted) return;
      setState(() => _photos.removeWhere((item) => item.id == photo.id));
      Navigator.of(context).maybePop();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not remove this item from Smara.'),
          ),
        );
      }
    }
  }

  Future<void> _sharePhoto(_PhotoItem photo) async {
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
          title: const Text('Share a copy of this photo'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Members of the selected circle will be able to view this copy. Your private photo stays in your gallery.',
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
      if (!mounted || circle == null) return;
      final confirm = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Confirm photo sharing'),
          content: Text('Share “${photo.name}” with ${circle.name}?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Share copy'),
            ),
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
          SnackBar(content: Text('Photo shared with ${circle.name}.')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not share this photo. Check your connection and try again.',
            ),
          ),
        );
      }
    }
  }

  void _showPerson(String name) => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(name),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final photo in _photos.where(
                  (item) => item.people.contains(name),
                ))
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.memory(
                      photo.bytes,
                      width: 100,
                      height: 100,
                      fit: BoxFit.cover,
                    ),
                  ),
              ],
            ),
            if (widget.contacts.isNotEmpty) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () {
                  Navigator.pop(context);
                  _suggestContactPhoto(name);
                },
                icon: const Icon(Icons.account_box_outlined),
                label: const Text('Suggest a contact photo'),
              ),
            ],
          ],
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

  Future<void> _suggestContactPhoto(String personName) async {
    final onChanged = widget.onContactsChanged;
    if (onChanged == null) return;
    final contact = await showDialog<ContactRecord>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Choose a confirmed contact'),
        content: SizedBox(
          width: 360,
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final contact in widget.contacts)
                ListTile(
                  title: Text(contact.name),
                  subtitle:
                      contact.name.toLowerCase() == personName.toLowerCase()
                      ? const Text('Name matches this confirmed photo label')
                      : null,
                  onTap: () => Navigator.pop(context, contact),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
    if (contact == null || !mounted) return;
    final candidates = _photos
        .where(
          (photo) =>
              photo.people.contains(personName) && photo.mediaType == 'image',
        )
        .toList();
    if (candidates.isEmpty) return;
    final chosen = await showDialog<_PhotoItem>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Review photo for ${contact.name}'),
        content: SizedBox(
          width: 440,
          height: 330,
          child: Column(
            children: [
              Text(
                'Choose from the photos you confirmed as $personName. Your choice updates this Smara contact profile only.',
              ),
              const SizedBox(height: 12),
              Expanded(
                child: GridView.count(
                  crossAxisCount: 3,
                  children: [
                    for (final photo in candidates)
                      InkWell(
                        onTap: () => Navigator.pop(context, photo),
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: Image.memory(photo.bytes, fit: BoxFit.cover),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
    if (chosen == null || !mounted) return;
    onChanged([
      for (final item in widget.contacts)
        item.id == contact.id
            ? item.copyWith(
                photoAssetId: chosen.id,
                previousPhotoAssetId: item.photoAssetId,
                photoSource: 'Confirmed photo group: $personName',
              )
            : item,
    ]);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Contact photo updated for ${contact.name}.')),
    );
  }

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
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (next != null && next.isNotEmpty && mounted) {
      setState(() {
        final index = _albums.indexOf(oldName);
        _albums[index] = next;
        final albumId = _albumIds.remove(oldName);
        if (albumId != null) _albumIds[next] = albumId;
        final detail = _albumDetails.remove(oldName);
        if (detail != null && albumId != null) {
          _albumDetails[next] = PhotoAlbum(
            id: albumId,
            title: next,
            description: detail.description,
            coverPhotoId: detail.coverPhotoId,
            isFavorite: detail.isFavorite,
          );
        }
        for (final photo in _photos.where(
          (item) => item.albums.contains(oldName),
        )) {
          photo.albums.remove(oldName);
          photo.albums.add(next);
          if (photo.album == oldName) photo.album = next;
        }
        if (_albumFilter == oldName) _albumFilter = next;
      });
      await _savePhotos();
    }
  }

  Future<void> _editAlbum(String title) async {
    final current = _albumDetails[title];
    final controller = TextEditingController(text: current?.description ?? '');
    final value = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Description for $title'),
        content: TextField(
          controller: controller,
          maxLength: 2000,
          maxLines: 4,
          decoration: const InputDecoration(labelText: 'Album description'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (value == null || !mounted) return;
    setState(() {
      _albumDetails[title] = PhotoAlbum(
        id: _albumIds[title]!,
        title: title,
        description: value,
        coverPhotoId: current?.coverPhotoId,
        isFavorite: current?.isFavorite ?? false,
      );
    });
    await _savePhotos();
  }

  Future<void> _chooseAlbumCover(String title) async {
    final eligible = _photos
        .where(
          (photo) => photo.albums.contains(title) && photo.mediaType == 'image',
        )
        .toList();
    if (eligible.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Add a photo to this album before choosing a cover.'),
        ),
      );
      return;
    }
    final selected = await showDialog<_PhotoItem>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Choose album cover'),
        content: SizedBox(
          width: 420,
          height: 320,
          child: GridView.count(
            crossAxisCount: 3,
            children: [
              for (final photo in eligible)
                InkWell(
                  onTap: () => Navigator.pop(context, photo),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Image.memory(photo.bytes, fit: BoxFit.cover),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
    if (selected == null || !mounted) return;
    final old = _albumDetails[title]!;
    setState(
      () => _albumDetails[title] = PhotoAlbum(
        id: old.id,
        title: old.title,
        description: old.description,
        coverPhotoId: selected.id,
        isFavorite: old.isFavorite,
      ),
    );
    await _savePhotos();
  }

  Future<void> _toggleAlbumFavorite(String title) async {
    final old = _albumDetails[title]!;
    setState(
      () => _albumDetails[title] = PhotoAlbum(
        id: old.id,
        title: old.title,
        description: old.description,
        coverPhotoId: old.coverPhotoId,
        isFavorite: !old.isFavorite,
      ),
    );
    await _savePhotos();
  }

  Future<void> _deleteAlbum(String album) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete album?'),
        content: const Text(
          'Photos stay in your gallery; only this album is removed.',
        ),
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
    if (confirm == true && mounted) {
      setState(() {
        final albumId = _albumIds.remove(album);
        if (albumId != null) _photoRepository.deleteAlbum(albumId);
        _albumDetails.remove(album);
        _albums.remove(album);
        for (final photo in _photos.where(
          (item) => item.albums.contains(album),
        )) {
          photo.albums.remove(album);
          if (photo.album == album) photo.album = photo.albums.firstOrNull;
        }
        if (_albumFilter == album) _albumFilter = null;
      });
      await _savePhotos();
    }
  }
}

class _PhotoViewer extends StatefulWidget {
  const _PhotoViewer({
    required this.photo,
    required this.albums,
    required this.onChanged,
    required this.recallService,
    required this.recallStories,
    required this.recallSuggestionsEnabled,
    required this.onRecallStorySaved,
    required this.onOpenChatWithContext,
    required this.onSpeechCapture,
    required this.onShare,
    required this.onDelete,
    required this.onOpenDeviceVideo,
    this.contributor,
  });
  final _PhotoItem photo;
  final List<String> albums;
  final VoidCallback onChanged;
  final GentleRecallService recallService;
  final List<RecallStory> recallStories;
  final bool recallSuggestionsEnabled;
  final ValueChanged<RecallStory>? onRecallStorySaved;
  final ValueChanged<GentleRecallContext>? onOpenChatWithContext;
  final Future<void> Function(ValueChanged<String> onResult)? onSpeechCapture;
  final VoidCallback onShare;
  final VoidCallback onDelete;
  final Future<VideoPlayerController?> Function(String) onOpenDeviceVideo;
  final String? contributor;
  @override
  State<_PhotoViewer> createState() => _PhotoViewerState();
}

class _PhotoViewerState extends State<_PhotoViewer> {
  VideoPlayerController? _videoController;
  bool _videoFailed = false;

  @override
  void initState() {
    super.initState();
    if (widget.photo.mediaType == 'video') {
      final sourceAssetId = widget.photo.sourceAssetId;
      if (sourceAssetId != null) {
        _initializeDeviceVideo(sourceAssetId);
      } else {
        final mime = widget.photo.name.toLowerCase().endsWith('.mov')
            ? 'video/quicktime'
            : 'video/mp4';
        _videoController =
            VideoPlayerController.networkUrl(
                Uri.dataFromBytes(widget.photo.bytes, mimeType: mime),
              )
              ..initialize()
                  .then((_) {
                    if (mounted) setState(() {});
                  })
                  .catchError((_) {
                    if (mounted) setState(() => _videoFailed = true);
                  });
      }
    }
  }

  Future<void> _initializeDeviceVideo(String assetId) async {
    try {
      final controller = await widget.onOpenDeviceVideo(assetId);
      if (controller == null) {
        if (mounted) setState(() => _videoFailed = true);
        return;
      }
      _videoController = controller;
      await controller.initialize();
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) setState(() => _videoFailed = true);
    }
  }

  @override
  void dispose() {
    _videoController?.dispose();
    super.dispose();
  }

  Future<void> _toggleFavorite() async {
    setState(() => widget.photo.isFavorite = !widget.photo.isFavorite);
    widget.onChanged();
  }

  Future<void> _tagPerson() async {
    final controller = TextEditingController();
    final value = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Name this person'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Verified name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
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
    appBar: AppBar(
      title: Text(widget.photo.name),
      actions: [
        IconButton(
          tooltip: widget.photo.isFavorite
              ? 'Remove favourite'
              : 'Add favourite',
          onPressed: _toggleFavorite,
          icon: Icon(
            widget.photo.isFavorite ? Icons.favorite : Icons.favorite_border,
          ),
        ),
        IconButton(
          tooltip: 'Share with Family Circle',
          onPressed: widget.onShare,
          icon: const Icon(Icons.group_add_outlined),
        ),
        PopupMenuButton<String>(
          tooltip: 'Photo options',
          onSelected: (value) {
            if (value == 'tag') _tagPerson();
            if (value == 'remove') widget.onDelete();
            if (widget.albums.contains(value)) {
              setState(() {
                if (!widget.photo.albums.add(value)) {
                  widget.photo.albums.remove(value);
                }
                widget.photo.album = widget.photo.albums.firstOrNull;
                widget.onChanged();
              });
            }
          },
          itemBuilder: (_) => [
            const PopupMenuItem(
              value: 'remove',
              child: Text('Remove from Smara'),
            ),
            const PopupMenuItem(value: 'tag', child: Text('Tag a person')),
            if (widget.albums.isNotEmpty) const PopupMenuDivider(),
            for (final album in widget.albums)
              PopupMenuItem(
                value: album,
                child: Text(
                  '${widget.photo.albums.contains(album) ? 'Remove from' : 'Add to'} $album',
                ),
              ),
          ],
        ),
      ],
    ),
    body: ColoredBox(
      color: Colors.white,
      child: Column(
        children: [
          Expanded(
            child: widget.photo.mediaType == 'video'
                ? Center(
                    child: _videoFailed
                        ? const Padding(
                            padding: EdgeInsets.all(24),
                            child: Text(
                              'This video format could not be played on this device.',
                            ),
                          )
                        : _videoController?.value.isInitialized == true
                        ? Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              AspectRatio(
                                aspectRatio:
                                    _videoController!.value.aspectRatio,
                                child: VideoPlayer(_videoController!),
                              ),
                              VideoProgressIndicator(
                                _videoController!,
                                allowScrubbing: true,
                              ),
                              IconButton(
                                tooltip: _videoController!.value.isPlaying
                                    ? 'Pause video'
                                    : 'Play video',
                                onPressed: () => setState(() {
                                  _videoController!.value.isPlaying
                                      ? _videoController!.pause()
                                      : _videoController!.play();
                                }),
                                icon: Icon(
                                  _videoController!.value.isPlaying
                                      ? Icons.pause_circle
                                      : Icons.play_circle,
                                  size: 42,
                                ),
                              ),
                            ],
                          )
                        : const CircularProgressIndicator(),
                  )
                : InteractiveViewer(
                    minScale: 0.7,
                    maxScale: 4,
                    child: Center(
                      child: Image.memory(
                        widget.photo.bytes,
                        fit: BoxFit.contain,
                      ),
                    ),
                  ),
          ),
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (widget.recallSuggestionsEnabled)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 10,
                      ),
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.favorite_border),
                        label: const Text('A little memory'),
                        onPressed: () {
                          final contextData = GentleRecallContext(
                            type: RecallContextType.photo,
                            subject: 'this photograph',
                            contentId: widget.photo.name,
                            confirmedDetails: {
                              if (widget.photo.album != null)
                                'Albums': widget.photo.albums.join(', '),
                              if (widget.photo.people.isNotEmpty)
                                'Confirmed people': widget.photo.people.join(
                                  ', ',
                                ),
                            },
                            savedStories: widget.recallStories
                                .where(
                                  (story) =>
                                      story.contextType ==
                                          RecallContextType.photo &&
                                      story.contentId == widget.photo.name,
                                )
                                .toList(),
                            languageCode: Localizations.localeOf(
                              context,
                            ).languageCode,
                          );
                          final detail = contextData.confirmedDetails.entries
                              .map((entry) => '${entry.key}: ${entry.value}')
                              .join('. ');
                          MemoryEngagementModal.show(
                            context,
                            contentId: 'photo:${widget.photo.id}',
                            question:
                                'Would you like to tell me something about this photograph?',
                            manager: ActiveRecallPromptManager.shared,
                            imageBytes: widget.photo.mediaType == 'image'
                                ? widget.photo.bytes
                                : null,
                            subtitle: detail.isEmpty ? null : detail,
                            hint: contextData.hasConfirmedDetails
                                ? widget.recallService.hintFor(contextData)
                                : null,
                            onSpeechCapture: widget.onSpeechCapture,
                            onContinue: (response) {
                              final continued = response.isEmpty
                                  ? contextData
                                  : GentleRecallContext(
                                      type: contextData.type,
                                      subject: contextData.subject,
                                      contentId: contextData.contentId,
                                      confirmedDetails: {
                                        ...contextData.confirmedDetails,
                                        'User response': response,
                                      },
                                      savedStories: contextData.savedStories,
                                      languageCode: contextData.languageCode,
                                    );
                              widget.onOpenChatWithContext?.call(continued);
                            },
                          );
                        },
                      ),
                    ),
                  ListTile(
                    leading: const Icon(Icons.people_outline),
                    title: const Text('People in this photo'),
                    subtitle: Text(
                      widget.photo.people.isEmpty
                          ? 'No verified people tagged'
                          : widget.photo.people.join(', '),
                    ),
                    trailing: IconButton(
                      tooltip: 'Tag a person',
                      onPressed: _tagPerson,
                      icon: const Icon(Icons.person_add_alt_1),
                    ),
                  ),
                  if (widget.photo.albums.isNotEmpty)
                    ListTile(
                      leading: const Icon(Icons.photo_album_outlined),
                      title: Text(widget.photo.albums.join(', ')),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
