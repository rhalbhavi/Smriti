import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';

import '../../core/models/everyday_records.dart';
import '../../core/models/music_library.dart';
import '../../core/models/music_intent.dart';
import '../../core/services/music_repository.dart';
import '../../core/services/youtube_music_service.dart';
import '../../core/theme/app_theme.dart';
import 'youtube_player_surface.dart';

class MusicScreen extends StatefulWidget {
  const MusicScreen({
    super.key,
    this.contacts = const [],
    this.repository,
    this.initialMusicIntent,
    this.onMusicIntentHandled,
    this.onPlayTrack,
    this.syncRevision = 0,
  });

  final List<ContactRecord> contacts;
  final MusicRepository? repository;
  final MusicIntent? initialMusicIntent;
  final ValueChanged<MusicIntent>? onMusicIntentHandled;
  final ValueChanged<MusicItem>? onPlayTrack;
  final int syncRevision;

  @override
  State<MusicScreen> createState() => _MusicScreenState();
}

class _MusicScreenState extends State<MusicScreen> {
  static const _uuid = Uuid();
  static const _musicPreferenceTags = <String>[
    'Pop',
    'Rock',
    'Alternative',
    'Alternative rock',
    'Indie',
    'Indie pop',
    'Indie rock',
    'Punk',
    'Post-punk',
    'Metal',
    'Heavy metal',
    'Metalcore',
    'Grunge',
    'Emo',
    'Shoegaze',
    'Classic rock',
    'Hard rock',
    'Progressive rock',
    'Hip-hop',
    'Rap',
    'Trap',
    'R&B',
    'Soul',
    'Neo-soul',
    'Funk',
    'Disco',
    'Motown',
    'Jazz',
    'Bebop',
    'Smooth jazz',
    'Blues',
    'Gospel',
    'Christian',
    'Electronic',
    'EDM',
    'House',
    'Deep house',
    'Techno',
    'Trance',
    'Dubstep',
    'Drum and bass',
    'UK garage',
    'Ambient',
    'Chillout',
    'Downtempo',
    'Synthwave',
    'Dance',
    'Lo-fi',
    'Country',
    'Bluegrass',
    'Folk',
    'Americana',
    'Singer-songwriter',
    'Acoustic',
    'Reggae',
    'Dancehall',
    'Ska',
    'Afrobeats',
    'Afrobeat',
    'Amapiano',
    'Highlife',
    'Bhangra',
    'Bollywood',
    'Indian classical',
    'Hindustani classical',
    'Carnatic',
    'Ghazal',
    'Qawwali',
    'Devotional',
    'Indian pop',
    'Film soundtrack',
    'Latin',
    'Salsa',
    'Bachata',
    'Merengue',
    'Reggaeton',
    'Cumbia',
    'Bossa nova',
    'Samba',
    'Tango',
    'Flamenco',
    'Mariachi',
    'Classical',
    'Baroque',
    'Opera',
    'Orchestral',
    'Chamber music',
    'Choral',
    'Instrumental',
    'Soundtrack',
    'K-pop',
    'J-pop',
    'C-pop',
    'Mandopop',
    'Cantopop',
    'Anime music',
    'New age',
    'Meditation',
    'Children’s music',
    'English',
    'Hindi',
    'Spanish',
    'Punjabi',
    'Tamil',
    'Telugu',
    'Malayalam',
    'Kannada',
    'Bengali',
    'Gujarati',
    'Marathi',
    'Urdu',
    'Arabic',
    'French',
    'German',
    'Italian',
    'Portuguese',
    'Japanese',
    'Korean',
    'Mandarin',
    'Turkish',
    'Persian',
    'Swahili',
  ];
  late final MusicRepository _repository =
      widget.repository ?? MusicRepository();
  final YouTubeMusicService _youtube = YouTubeMusicService();
  MusicLibrarySnapshot _library = const MusicLibrarySnapshot();
  bool _loading = true;
  bool _searching = false;
  bool _querySearching = false;
  int _musicSearchGeneration = 0;
  Timer? _musicSearchDebounce;
  String? _searchError;
  List<MusicItem> _searchResults = const [];
  final _queryController = TextEditingController();
  final _preferenceSearchController = TextEditingController();
  String _preferenceQuery = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant MusicScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.syncRevision != oldWidget.syncRevision) {
      unawaited(_load());
    }
    final intent = widget.initialMusicIntent;
    if (intent != null && intent != oldWidget.initialMusicIntent) {
      unawaited(_applyMusicIntent(intent));
    }
  }

  @override
  void dispose() {
    _musicSearchDebounce?.cancel();
    _queryController.dispose();
    _preferenceSearchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final loaded = await _repository.load();
    if (!mounted) return;
    setState(() {
      _library = _withLikedSongsPlaylist(loaded);
      _loading = false;
    });
    await _repository.save(_library);
    final favorite = _favoritePlaylist;
    if (_library.preferences.isNotEmpty &&
        (favorite?.lastRefreshedAt == null ||
            DateTime.now().difference(favorite!.lastRefreshedAt!) >=
                const Duration(days: 7))) {
      unawaited(_refreshFavoritePlaylist(showMessage: false));
    }
    final intent = widget.initialMusicIntent;
    if (intent != null) await _applyMusicIntent(intent);
  }

  MusicPlaylist? get _favoritePlaylist =>
      _library.playlists.where((playlist) => playlist.isFavorite).firstOrNull;

  MusicLibrarySnapshot _withLikedSongsPlaylist(MusicLibrarySnapshot library) {
    final index = library.playlists.indexWhere(
      (playlist) => playlist.name.trim().toLowerCase() == 'liked songs',
    );
    if (index >= 0) {
      final playlists = [...library.playlists];
      playlists[index] = playlists[index].copyWith(
        videoIds: library.likedVideoIds.toList(),
      );
      return library.copyWith(playlists: playlists);
    }
    return library.copyWith(
      playlists: [
        MusicPlaylist(
          id: 'liked-songs',
          name: 'Liked Songs',
          description: 'Songs you have liked.',
          videoIds: library.likedVideoIds.toList(),
        ),
        ...library.playlists,
      ],
    );
  }

  Future<void> _refreshFavoritePlaylist({bool showMessage = true}) async {
    if (_searching) return;
    final favorite = _favoritePlaylist;
    if (favorite == null || _library.preferences.isEmpty) {
      if (showMessage) _message('Select a music tag first.');
      return;
    }
    setState(() {
      _searching = true;
      _searchError = null;
    });
    try {
      final results = <MusicItem>[];
      for (final preference in _library.preferences.take(5)) {
        results.addAll(await _youtube.search(preference));
      }
      final priorAutoIds = favorite.autoRecommendedVideoIds.toSet();
      final preservedIds = favorite.videoIds
          .where((id) => !priorAutoIds.contains(id))
          .toSet();
      final knownIds = _library.items.map((item) => item.videoId).toSet();
      final recommendations = <MusicItem>[];
      final recommendationIds = <String>{};
      for (final item in results) {
        if (preservedIds.contains(item.videoId) ||
            _library.likedVideoIds.contains(item.videoId) ||
            !recommendationIds.add(item.videoId)) {
          continue;
        }
        recommendations.add(item);
        if (recommendations.length == 12) break;
      }
      final autoIds = recommendations.map((item) => item.videoId).toList();
      final newItems = [
        ..._library.items,
        ...recommendations.where((item) => !knownIds.contains(item.videoId)),
      ];
      final likedIds = _library.likedVideoIds.where(
        (id) => knownIds.contains(id) || recommendationIds.contains(id),
      );
      final updatedPlaylist = favorite.copyWith(
        videoIds: {...preservedIds, ...likedIds, ...autoIds}.toList(),
        autoRecommendedVideoIds: autoIds,
        updatedAt: DateTime.now(),
        lastRefreshedAt: DateTime.now(),
      );
      await _update(
        _library.copyWith(
          items: newItems,
          playlists: _library.playlists
              .map(
                (playlist) =>
                    playlist.id == favorite.id ? updatedPlaylist : playlist,
              )
              .toList(),
        ),
      );
      if (showMessage) _message('Favorite songs refreshed from your tastes.');
    } on YouTubeMusicException catch (error) {
      if (showMessage) _message(error.message);
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _applyMusicIntent(MusicIntent intent) async {
    final event = MusicIntent(
      eventType: intent.eventType,
      value: intent.value,
      source: intent.source,
      createdAt: DateTime.now(),
    );
    if (intent.eventType == 'music_requested') {
      await _update(
        _library.copyWith(
          events: [..._library.events, event].take(200).toList(),
        ),
      );
      _queryController.text = intent.value;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _searchMusic();
      });
    } else if (intent.eventType == 'music_preference_confirmed') {
      final preferences =
          _library.preferences.any(
            (item) => item.toLowerCase() == intent.value.toLowerCase(),
          )
          ? _library.preferences
          : [..._library.preferences, intent.value];
      await _update(
        _library.copyWith(
          preferences: preferences,
          events: [..._library.events, event].take(200).toList(),
        ),
      );
    } else if (intent.eventType == 'music_import_link') {
      await _addSong(initialLink: intent.value);
    } else if (intent.eventType == 'music_create_playlist') {
      final accepted = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Create this playlist?'),
          content: Text('Create a playlist called “${intent.value}”?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Create'),
            ),
          ],
        ),
      );
      if (accepted == true && mounted) {
        if (_library.playlists.any(
          (playlist) =>
              playlist.name.toLowerCase() == intent.value.toLowerCase(),
        )) {
          _message('A playlist with that name already exists.');
        } else {
          await _update(
            _library.copyWith(
              playlists: [
                ..._library.playlists,
                MusicPlaylist(id: _uuid.v4(), name: intent.value),
              ],
            ),
          );
          _message('Playlist created.');
        }
      }
    }
    widget.onMusicIntentHandled?.call(intent);
  }

  Future<void> _update(MusicLibrarySnapshot value) async {
    setState(() => _library = value);
    await _repository.save(value);
  }

  MusicItem? _item(String id) =>
      _library.items.where((item) => item.videoId == id).firstOrNull;

  String _videoId(String input) {
    final uri = Uri.tryParse(input.trim());
    if (uri == null) return '';
    final host = uri.host.toLowerCase();
    if (host == 'youtu.be') {
      return uri.pathSegments.isEmpty
          ? ''
          : _validVideoId(uri.pathSegments.first);
    }
    if ({
      'youtube.com',
      'www.youtube.com',
      'm.youtube.com',
      'music.youtube.com',
    }.contains(host)) {
      if (uri.path == '/watch') {
        return _validVideoId(uri.queryParameters['v'] ?? '');
      }
      if (uri.pathSegments.length >= 2 &&
          {'embed', 'shorts', 'live'}.contains(uri.pathSegments.first)) {
        return _validVideoId(uri.pathSegments[1]);
      }
    }
    return '';
  }

  String _validVideoId(String id) =>
      RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(id) ? id : '';

  String _whatsAppPhone(String input) {
    var value = input.trim();
    if (value.startsWith('00')) value = '+${value.substring(2)}';
    if (!value.startsWith('+')) return '';
    final digits = value.substring(1).replaceAll(RegExp(r'\D'), '');
    return digits.length >= 8 && digits.length <= 15 ? digits : '';
  }

  Future<void> _addSong({String? initialLink}) async {
    final link = TextEditingController(text: initialLink ?? '');
    final title = TextEditingController();
    final artist = TextEditingController();
    String? sharedByContact;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Add a song link'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: link,
                  autofocus: true,
                  keyboardType: TextInputType.url,
                  decoration: InputDecoration(
                    labelText: 'YouTube link',
                    hintText: 'Paste a song link',
                    suffixIcon: IconButton(
                      tooltip: 'Paste YouTube link',
                      icon: const Icon(Icons.content_paste),
                      onPressed: () async {
                        final value = await Clipboard.getData(
                          Clipboard.kTextPlain,
                        );
                        if (value?.text != null) link.text = value!.text!;
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: title,
                  decoration: const InputDecoration(
                    labelText: 'Song title (optional if online lookup works)',
                  ),
                ),
                TextField(
                  controller: artist,
                  decoration: const InputDecoration(
                    labelText: 'Artist (optional)',
                  ),
                ),
                if (widget.contacts.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: sharedByContact,
                    decoration: const InputDecoration(
                      labelText: 'Shared with me by (optional)',
                    ),
                    items: [
                      for (final contact in widget.contacts)
                        DropdownMenuItem(
                          value: contact.name,
                          child: Text(
                            contact.relationshipConfirmed &&
                                    contact.relationship.trim().isNotEmpty
                                ? '${contact.name} (${contact.relationship})'
                                : contact.name,
                          ),
                        ),
                    ],
                    onChanged: (value) =>
                        setDialogState(() => sharedByContact = value),
                  ),
                ],
                const SizedBox(height: 8),
                const Text(
                  'Online lookup uses YouTube metadata. Enter a title yourself if lookup is unavailable.',
                  style: TextStyle(fontSize: 13),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Save song'),
            ),
          ],
        ),
      ),
    );
    if (accepted != true || !mounted) return;
    final id = _videoId(link.text);
    if (id.isEmpty) {
      _message('Enter a valid YouTube link.');
      return;
    }
    if (_item(id) != null) {
      _message('This song is already in My Library.');
      return;
    }
    MusicItem? metadata;
    if (title.text.trim().isEmpty) {
      try {
        metadata = await _youtube.lookupVideo(id);
      } on YouTubeMusicException catch (error) {
        _message(error.message);
        return;
      }
      if (metadata == null) {
        _message('YouTube could not verify that public video.');
        return;
      }
    }
    final item = MusicItem(
      videoId: id,
      title: title.text.trim().isNotEmpty ? title.text.trim() : metadata!.title,
      artist: artist.text.trim().isNotEmpty
          ? artist.text.trim()
          : metadata?.artist ?? '',
      thumbnailUrl: metadata?.thumbnailUrl.isNotEmpty == true
          ? metadata!.thumbnailUrl
          : 'https://i.ytimg.com/vi/$id/hqdefault.jpg',
      addedAt: DateTime.now(),
    );
    final shares = [..._library.shareIntents];
    if (sharedByContact != null) {
      shares.add({
        'direction': 'incoming',
        'video_id': id,
        'contact_name': sharedByContact,
        'status': 'imported_by_user',
        'source': 'manual_link_import',
        'created_at': DateTime.now().toIso8601String(),
      });
    }
    await _update(
      _library.copyWith(
        items: [..._library.items, item],
        shareIntents: shares,
        events: [
          ..._library.events,
          MusicIntent(
            eventType: 'music_saved',
            value: item.title,
            videoId: item.videoId,
            source: sharedByContact == null ? 'manual_import' : 'shared_import',
            createdAt: DateTime.now(),
          ),
        ].take(200).toList(),
      ),
    );
    _message('Added to My Library.');
  }

  void _onMusicQueryChanged(String value) {
    _musicSearchDebounce?.cancel();
    final generation = ++_musicSearchGeneration;
    final query = value.trim();
    if (query.length < 2) {
      setState(() {
        _querySearching = false;
        _searchError = null;
        _searchResults = const [];
      });
      return;
    }
    setState(() {
      _querySearching = true;
      _searchError = null;
      _searchResults = const [];
    });
    _musicSearchDebounce = Timer(
      const Duration(milliseconds: 400),
      () => _searchMusic(query, generation),
    );
  }

  void _clearMusicSearch() {
    _musicSearchDebounce?.cancel();
    ++_musicSearchGeneration;
    _queryController.clear();
    setState(() {
      _querySearching = false;
      _searchError = null;
      _searchResults = const [];
    });
  }

  Future<void> _searchMusic([String? requestedQuery, int? generation]) async {
    final query = (requestedQuery ?? _queryController.text).trim();
    if (query.length < 2 ||
        (generation != null && generation != _musicSearchGeneration)) {
      return;
    }
    if (generation == null) _musicSearchDebounce?.cancel();
    final requestGeneration = generation ?? ++_musicSearchGeneration;
    setState(() {
      _querySearching = true;
      _searchError = null;
    });
    try {
      final items = await _youtube.search(query);
      if (!mounted || requestGeneration != _musicSearchGeneration) return;
      setState(() => _searchResults = items);
    } on YouTubeMusicException catch (error) {
      if (!mounted || requestGeneration != _musicSearchGeneration) return;
      setState(() {
        _searchResults = const [];
        _searchError = error.message;
      });
    } finally {
      if (mounted && requestGeneration == _musicSearchGeneration) {
        setState(() => _querySearching = false);
      }
    }
  }

  Widget _exploreMusicHeading() => LayoutBuilder(
    builder: (context, constraints) {
      final searchField = TextField(
        controller: _queryController,
        textInputAction: TextInputAction.search,
        onChanged: _onMusicQueryChanged,
        onSubmitted: (_) => _searchMusic(),
        decoration: _musicSearchDecoration(
          'Search YouTube music',
          showClear: _queryController.text.isNotEmpty,
          onClear: _clearMusicSearch,
        ),
      );
      final heading = Text(
        'Explore Music',
        style: Theme.of(context).textTheme.titleLarge,
      );
      if (constraints.maxWidth < 620) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            heading,
            const SizedBox(height: 8),
            searchField,
          ],
        );
      }
      return Row(
        children: [
          heading,
          const SizedBox(width: 16),
          Expanded(child: searchField),
        ],
      );
    },
  );

  String _durationLabel(int? seconds) {
    if (seconds == null || seconds < 0) return '—';
    final hours = seconds ~/ 3600;
    final minutes = (seconds % 3600) ~/ 60;
    final remainder = seconds % 60;
    final secondsText = remainder.toString().padLeft(2, '0');
    if (hours > 0) {
      return '$hours:${minutes.toString().padLeft(2, '0')}:$secondsText';
    }
    return '$minutes:$secondsText';
  }

  Widget _buildMusicSearchResults() {
    if (_queryController.text.trim().length < 2) return const SizedBox.shrink();
    if (_querySearching) {
      return Card(
        margin: const EdgeInsets.only(top: 6),
        child: const ListTile(
          dense: true,
          title: Text('Searching YouTube music…'),
          trailing: SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }
    if (_searchError != null) {
      return Card(
        margin: const EdgeInsets.only(top: 6),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Text(_searchError!),
        ),
      );
    }
    if (_searchResults.isEmpty) {
      return Card(
        margin: const EdgeInsets.only(top: 6),
        child: const Padding(
          padding: EdgeInsets.all(14),
          child: Text('No matching songs found.'),
        ),
      );
    }
    return Card(
      margin: const EdgeInsets.only(top: 6),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        height: 360,
        child: ListView.builder(
          itemExtent: 72,
          itemCount: _searchResults.length,
          itemBuilder: (context, index) {
            final item = _searchResults[index];
            final liked = _library.likedVideoIds.contains(item.videoId);
            return ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 12),
              leading: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(
                  width: 48,
                  height: 48,
                  child: _artwork(item, fit: BoxFit.cover),
                ),
              ),
              title: Text(
                item.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                item.artist,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: SizedBox(
                width: 112,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Text(
                      _durationLabel(item.durationSeconds),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    IconButton(
                      tooltip: liked
                          ? 'Remove from Liked Songs'
                          : 'Add to Liked Songs',
                      onPressed: () => _toggleLike(item),
                      icon: Icon(
                        liked ? Icons.favorite : Icons.favorite_border,
                        color: liked ? Colors.pink : null,
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Future<void> _toggleMusicPreference(String value) async {
    final existing = _library.preferences.where(
      (preference) => preference.toLowerCase() == value.toLowerCase(),
    );
    if (existing.isNotEmpty) {
      await _update(
        _library.copyWith(
          preferences: _library.preferences
              .where(
                (preference) => preference.toLowerCase() != value.toLowerCase(),
              )
              .toList(),
        ),
      );
      return;
    }
    if (_library.preferences.length >= 5) {
      _message('You can choose up to 5 favorite genres or styles.');
      return;
    }
    await _update(
      _library.copyWith(
        preferences: [..._library.preferences, value],
        events: [
          ..._library.events,
          MusicIntent(
            eventType: 'music_preference_confirmed',
            value: value,
            source: 'music_screen',
            createdAt: DateTime.now(),
          ),
        ].take(200).toList(),
      ),
    );
  }

  Future<void> _toggleLike(MusicItem item) async {
    final next = {..._library.likedVideoIds};
    if (!next.add(item.videoId)) next.remove(item.videoId);
    final items = _library.items.any((entry) => entry.videoId == item.videoId)
        ? _library.items
        : [item.copyWithAddedAt(DateTime.now()), ..._library.items];
    final likedPlaylist = _library.playlists
        .where(
          (playlist) => playlist.name.trim().toLowerCase() == 'liked songs',
        )
        .firstOrNull;
    await _update(
      _library.copyWith(
        items: items,
        likedVideoIds: next,
        playlists: likedPlaylist == null
            ? _library.playlists
            : _library.playlists
                  .map(
                    (playlist) => playlist.id == likedPlaylist.id
                        ? playlist.copyWith(
                            videoIds: next.toList(),
                            updatedAt: DateTime.now(),
                          )
                        : playlist,
                  )
                  .toList(),
        events: [
          ..._library.events,
          MusicIntent(
            eventType: next.contains(item.videoId)
                ? 'music_liked'
                : 'music_unliked',
            value: item.title,
            videoId: item.videoId,
            source: 'music_screen',
            createdAt: DateTime.now(),
          ),
        ].take(200).toList(),
      ),
    );
  }

  Future<void> _createPlaylist() async {
    final input = TextEditingController();
    final value = await showDialog<String>(
      context: context,
      builder: (context) {
        final contentWidth =
            (MediaQuery.sizeOf(context).width - 96)
                .clamp(224.0, 420.0)
                .toDouble();
        return AlertDialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 24,
          ),
          title: Text(
            'Create a playlist',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          content: SizedBox(
            width: contentWidth,
            child: Row(
              children: [
                const Text('Playlist name'),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: input,
                    autofocus: true,
                    decoration: const InputDecoration(
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(context),
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.cancelButton,
                foregroundColor: AppTheme.ink,
              ),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, input.text.trim()),
              child: const Text('Create'),
            ),
          ],
        );
      },
    );
    input.dispose();
    if (value == null || value.isEmpty) return;
    if (_library.playlists.any(
      (p) => p.name.toLowerCase() == value.toLowerCase(),
    )) {
      _message('A playlist with that name already exists.');
      return;
    }
    await _update(
      _library.copyWith(
        playlists: [
          ..._library.playlists,
          MusicPlaylist(id: _uuid.v4(), name: value),
        ],
      ),
    );
  }

  Future<void> _addToPlaylist(MusicItem item) async {
    final available = _library.playlists
        .where((p) => !p.videoIds.contains(item.videoId))
        .toList();
    if (available.isEmpty) {
      _message('This song is already in each of your playlists.');
      return;
    }
    final selected = await showDialog<MusicPlaylist>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Add to a playlist'),
        children: [
          for (final playlist in available)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, playlist),
              child: Text(playlist.name),
            ),
        ],
      ),
    );
    if (selected == null) return;
    await _update(
      _library.copyWith(
        playlists: _library.playlists
            .map(
              (p) => p.id == selected.id
                  ? p.copyWith(
                      videoIds: [...p.videoIds, item.videoId],
                      updatedAt: DateTime.now(),
                    )
                  : p,
            )
            .toList(),
      ),
    );
  }

  Future<void> _renamePlaylist(MusicPlaylist playlist) async {
    final controller = TextEditingController(text: playlist.name);
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Rename playlist'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Playlist name'),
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
    if (name == null || name.isEmpty || name == playlist.name) return;
    if (_library.playlists.any(
      (item) =>
          item.id != playlist.id &&
          item.name.toLowerCase() == name.toLowerCase(),
    )) {
      _message('A playlist with that name already exists.');
      return;
    }
    await _update(
      _library.copyWith(
        playlists: _library.playlists
            .map(
              (item) => item.id == playlist.id
                  ? item.copyWith(name: name, updatedAt: DateTime.now())
                  : item,
            )
            .toList(),
      ),
    );
  }

  Future<void> _removeFromPlaylist(
    MusicPlaylist playlist,
    MusicItem item,
  ) async {
    await _update(
      _library.copyWith(
        playlists: _library.playlists
            .map(
              (current) => current.id == playlist.id
                  ? current.copyWith(
                      videoIds: current.videoIds
                          .where((id) => id != item.videoId)
                          .toList(),
                      updatedAt: DateTime.now(),
                    )
                  : current,
            )
            .toList(),
      ),
    );
  }

  Future<void> _shareWith(MusicItem item) async {
    final available = widget.contacts
        .where((contact) => _whatsAppPhone(contact.phone).isNotEmpty)
        .toList();
    if (available.isEmpty && _library.groups.isEmpty) {
      _message(
        'Add an international phone number beginning with + in My Contacts first.',
      );
      return;
    }
    final selected = <ContactRecord>{};
    final selectedGroups = <String>{};
    var contactQuery = '';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Share this song with'),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  decoration: const InputDecoration(
                    labelText: 'Search contacts',
                    prefixIcon: Icon(Icons.search),
                  ),
                  onChanged: (value) => setDialogState(
                    () => contactQuery = value.trim().toLowerCase(),
                  ),
                ),
                const SizedBox(height: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 340),
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final contact in available.where(
                        (item) =>
                            item.name.toLowerCase().contains(contactQuery),
                      ))
                        CheckboxListTile(
                          value: selected.contains(contact),
                          title: Text(contact.name),
                          subtitle: Text(
                            contact.relationshipConfirmed &&
                                    contact.relationship.trim().isNotEmpty
                                ? '${contact.relationship} · ${contact.phone}'
                                : contact.phone,
                          ),
                          onChanged: (value) => setDialogState(() {
                            if (value == true) {
                              selected.add(contact);
                            } else {
                              selected.remove(contact);
                            }
                          }),
                        ),
                      if (_library.groups.isNotEmpty) ...[
                        const Divider(),
                        const ListTile(
                          dense: true,
                          title: Text('My groups'),
                          subtitle: Text(
                            'Choose the group here, then confirm in WhatsApp. Smara does not read group membership.',
                          ),
                        ),
                        for (final group in _library.groups)
                          CheckboxListTile(
                            value: selectedGroups.contains(group.id),
                            title: Text(group.name),
                            subtitle: const Text('WhatsApp group'),
                            onChanged: (value) => setDialogState(() {
                              if (value == true) {
                                selectedGroups.add(group.id);
                              } else {
                                selectedGroups.remove(group.id);
                              }
                            }),
                          ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: selected.isEmpty && selectedGroups.isEmpty
                  ? null
                  : () => Navigator.pop(context, true),
              child: Text(
                'Continue to WhatsApp (${selected.length + selectedGroups.length})',
              ),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true) return;
    final selectedContacts = selected.toList();
    final intents = [..._library.shareIntents];
    for (var index = 0; index < selectedContacts.length; index++) {
      final contact = selectedContacts[index];
      final phone = _whatsAppPhone(contact.phone);
      final text =
          'Thought you might enjoy this song! ${item.title}'
          '${item.artist.isEmpty ? '' : ' — ${item.artist}'} ${item.videoUrl}';
      final uri = Uri.https('wa.me', '/$phone', {'text': text});
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      intents.add({
        'direction': 'outgoing',
        'video_id': item.videoId,
        'contact_name': contact.name,
        'status': opened ? 'share_initiated' : 'prepared',
        'created_at': DateTime.now().toIso8601String(),
      });
      await _update(
        _library.copyWith(
          shareIntents: [...intents],
          events: [
            ..._library.events,
            MusicIntent(
              eventType: 'music_shared',
              value: contact.name,
              videoId: item.videoId,
              source: 'whatsapp_handoff',
              createdAt: DateTime.now(),
            ),
          ].take(200).toList(),
        ),
      );
      if (!opened && mounted) {
        await Clipboard.setData(ClipboardData(text: text));
        _message('WhatsApp could not open. The song link was copied.');
      }
      if (index < selectedContacts.length - 1 && mounted) {
        final proceed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Continue sharing?'),
            content: Text(
              'Next: ${selectedContacts[index + 1].name}. Complete or cancel the current share in WhatsApp first.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Stop'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Next person'),
              ),
            ],
          ),
        );
        if (proceed != true) break;
      }
    }
    for (final groupId in selectedGroups) {
      final group = _library.groups
          .where((entry) => entry.id == groupId)
          .firstOrNull;
      if (group == null) continue;
      final text =
          'Thought you might enjoy this song! ${item.title}'
          '${item.artist.isEmpty ? '' : ' — ${item.artist}'} ${item.videoUrl}';
      final opened = await launchUrl(
        Uri.https('wa.me', '/', {'text': text}),
        mode: LaunchMode.externalApplication,
      );
      var userConfirmedSent = false;
      if (opened && mounted) {
        userConfirmedSent =
            await showDialog<bool>(
              context: context,
              builder: (context) => AlertDialog(
                title: Text('Share with ${group.name}?'),
                content: const Text(
                  'Smara cannot verify the WhatsApp recipient. Confirm only if you sent it to this group.',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('Not sent'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('I sent it'),
                  ),
                ],
              ),
            ) ??
            false;
      }
      final groupIntent = {
        'direction': 'outgoing_group',
        'video_id': item.videoId,
        'group_id': group.id,
        'group_name': group.name,
        'status': userConfirmedSent
            ? 'user_confirmed_sent'
            : opened
            ? 'share_initiated'
            : 'prepared',
        'created_at': DateTime.now().toIso8601String(),
      };
      await _update(
        _library.copyWith(
          shareIntents: [..._library.shareIntents, groupIntent],
          events: [
            ..._library.events,
            MusicIntent(
              eventType: 'music_shared',
              value: group.name,
              videoId: item.videoId,
              source: userConfirmedSent
                  ? 'user_confirmed_group_share'
                  : 'whatsapp_group_handoff',
              createdAt: DateTime.now(),
            ),
          ].take(200).toList(),
        ),
      );
      if (!opened) {
        await Clipboard.setData(ClipboardData(text: text));
        _message('WhatsApp could not open. The song link was copied.');
      }
    }
    if (mounted) {
      _message(
        'Sharing was prepared in WhatsApp. Sending and delivery are not confirmed by Smara.',
      );
    }
  }

  Future<void> _play(MusicItem item) async {
    final onPlayTrack = widget.onPlayTrack;
    if (onPlayTrack != null) {
      onPlayTrack(item);
      unawaited(_recordPlaybackStarted(item));
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        child: SizedBox(
          width: (MediaQuery.sizeOf(dialogContext).width - 24).clamp(
            280.0,
            720.0,
          ),
          height: (MediaQuery.sizeOf(dialogContext).height - 60).clamp(
            280.0,
            440.0,
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    IconButton(
                      tooltip: _library.likedVideoIds.contains(item.videoId)
                          ? 'Unlike song'
                          : 'Like song',
                      onPressed: () => _toggleLike(item),
                      icon: Icon(
                        _library.likedVideoIds.contains(item.videoId)
                            ? Icons.favorite
                            : Icons.favorite_border,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Share with',
                      onPressed: () => _shareWith(item),
                      icon: const Icon(Icons.share_outlined),
                    ),
                    IconButton(
                      tooltip: 'Close player',
                      onPressed: () => Navigator.pop(dialogContext),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                if (item.artist.isNotEmpty)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(item.artist),
                  ),
                const SizedBox(height: 10),
                Expanded(
                  child: YouTubePlayerSurface(
                    videoId: item.videoId,
                    onPlaybackStarted: () => _recordPlaybackStarted(item),
                    onError: (message) {
                      Navigator.of(dialogContext).pop();
                      _message(message);
                    },
                    onOpenExternal: () => _openExternal(item),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openExternal(MusicItem item) async {
    final opened = await launchUrl(
      Uri.parse(item.videoUrl),
      mode: LaunchMode.externalApplication,
    );
    if (!opened && mounted) _message('YouTube could not be opened.');
  }

  Future<void> _recordPlaybackStarted(MusicItem item) async {
    final timestamp = DateTime.now();
    final playedAt = {..._library.playedAtByVideoId, item.videoId: timestamp};
    final recent = [
      item.videoId,
      ..._library.recentVideoIds.where((id) => id != item.videoId),
    ].take(30).toList();
    await _update(
      _library.copyWith(
        items: _item(item.videoId) == null
            ? [..._library.items, item]
            : _library.items,
        recentVideoIds: recent,
        playedAtByVideoId: playedAt,
        events: [
          ..._library.events,
          MusicIntent(
            eventType: 'music_playback_started',
            value: item.title,
            videoId: item.videoId,
            source: 'youtube_iframe',
            createdAt: timestamp,
          ),
        ].take(200).toList(),
      ),
    );
  }

  void _message(String value) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(value)));

  String _dateLabel(DateTime value) =>
      '${value.day}/${value.month}/${value.year}';

  Widget _musicPreferenceHeading() => LayoutBuilder(
    builder: (context, constraints) {
      final searchWidth =
          constraints.maxWidth < 340 ? constraints.maxWidth : 340.0;
      final searchField = SizedBox(
        width: searchWidth,
        child: _musicPreferenceSearchField(),
      );
      final heading = Text(
        'My Favorite Genres',
        style: Theme.of(context).textTheme.titleLarge,
      );
      if (constraints.maxWidth < 620) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            heading,
            const SizedBox(height: 8),
            Align(alignment: Alignment.centerRight, child: searchField),
          ],
        );
      }
      return Row(
        children: [
          Expanded(child: heading),
          const SizedBox(width: 16),
          searchField,
        ],
      );
    },
  );

  Widget _musicPreferenceSearchField() => TextField(
    controller: _preferenceSearchController,
    onChanged: (value) => setState(() => _preferenceQuery = value.trim()),
    decoration: _musicSearchDecoration(
      'Search music tags',
      showClear: _preferenceQuery.isNotEmpty,
      onClear: () {
        _preferenceSearchController.clear();
        setState(() => _preferenceQuery = '');
      },
    ),
  );

  InputDecoration _musicSearchDecoration(
    String hint, {
    bool showClear = false,
    VoidCallback? onClear,
  }) => InputDecoration(
    hintText: hint,
    prefixIcon: const Icon(Icons.search),
    suffixIcon: showClear
        ? IconButton(
            tooltip: 'Clear search',
            onPressed: onClear,
            icon: const Icon(Icons.close),
          )
        : null,
  );

  Widget _buildMusicPreferenceTags() {
    if (_library.preferences.isEmpty) {
      return const Padding(
        padding: EdgeInsets.only(top: 8),
        child: Text('Search to choose up to 5 genres or styles.'),
      );
    }
    return SizedBox(
      height: 42,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _library.preferences.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final tag = _library.preferences[index];
          return InputChip(
            label: Text(tag),
            onDeleted: () => _toggleMusicPreference(tag),
          );
        },
      ),
    );
  }

  Widget _buildMusicPreferenceResults() {
    final query = _preferenceQuery.toLowerCase();
    if (query.isEmpty) return const SizedBox.shrink();
    final optionsByKey = <String, String>{
      for (final tag in _musicPreferenceTags) tag.toLowerCase(): tag,
      for (final tag in _library.preferences) tag.toLowerCase(): tag,
    };
    final options = optionsByKey.values
        .where((tag) => tag.toLowerCase().contains(query))
        .toList();
    return Card(
      margin: const EdgeInsets.only(top: 6),
      clipBehavior: Clip.antiAlias,
      child: options.isEmpty
          ? const Padding(
              padding: EdgeInsets.all(16),
              child: Text('No matching music tags.'),
            )
          : ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 260),
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: options.length,
                itemBuilder: (context, index) {
                  final tag = options[index];
                  final selected = _library.preferences.any(
                    (preference) =>
                        preference.toLowerCase() == tag.toLowerCase(),
                  );
                  return ListTile(
                    dense: true,
                    title: Text(tag),
                    trailing: IconButton(
                      tooltip: selected
                          ? 'Remove $tag from favorite genres'
                          : 'Add $tag to favorite genres',
                      onPressed: () => _toggleMusicPreference(tag),
                      icon: Icon(
                        selected ? Icons.favorite : Icons.favorite_border,
                        color: selected ? Colors.redAccent : null,
                      ),
                    ),
                  );
                },
              ),
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    return ListView(
      padding: const EdgeInsets.fromLTRB(22, 20, 22, 28),
      children: [
        Text('Music', style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 18),
        _musicPreferenceHeading(),
        const SizedBox(height: 8),
        _buildMusicPreferenceTags(),
        _buildMusicPreferenceResults(),
        const SizedBox(height: 18),
        _exploreMusicHeading(),
        _buildMusicSearchResults(),
        const SizedBox(height: 8),
        if (_library.items.isEmpty)
          _empty(
            'Search YouTube or paste a link to save music in My Library. Search needs an authenticated account and configured API service.',
          )
        else
          SizedBox(
            height: 244,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _library.items.length,
              separatorBuilder: (_, __) => const SizedBox(width: 12),
              itemBuilder: (context, index) =>
                  SizedBox(width: 184, child: _songCard(_library.items[index])),
            ),
          ),
        const SizedBox(height: 20),
        _sectionHeading('Recently Played'),
        if (_library.recentVideoIds.isEmpty)
          _empty('Songs I listen to will appear here.')
        else
          ..._library.recentVideoIds
              .map(_item)
              .whereType<MusicItem>()
              .take(5)
              .map(_songRow),
        const SizedBox(height: 20),
        _sectionHeading(
          'My Playlists',
          trailing: FilledButton.tonalIcon(
            onPressed: _createPlaylist,
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 56),
              padding: const EdgeInsets.symmetric(horizontal: 12),
            ),
            icon: const Icon(Icons.add, size: 18),
            label: const Text('New playlist'),
          ),
        ),
        LayoutBuilder(
          builder: (context, constraints) {
            final gridWidth = constraints.maxWidth.clamp(0.0, 352.0).toDouble();
            final cardWidth = (gridWidth - 12) / 2;
            return Align(
              alignment: Alignment.centerLeft,
              child: SizedBox(
                width: gridWidth,
                child: GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: _library.playlists.length,
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                    mainAxisExtent: cardWidth + 110,
                  ),
                  itemBuilder: (context, index) =>
                      _playlistCard(_library.playlists[index]),
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 20),
        _sectionHeading('Music with my People'),
        _musicWithPeople(),
        const SizedBox(height: 20),
        _sectionHeading('Music Shared with Me'),
        _incomingMusic(),
        const SizedBox(height: 18),
        const Text(
          'Cloud sync needs a signed-in Supabase account and the music migration. Search needs the configured Smara API. Web playback uses YouTube’s embedded player; other platforms open YouTube.',
          style: TextStyle(color: AppTheme.ink, fontSize: 14),
        ),
      ],
    );
  }

  Widget _sectionHeading(String title, {Widget? trailing}) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(
      children: [
        Expanded(
          child: Text(title, style: Theme.of(context).textTheme.titleLarge),
        ),
        if (trailing != null) trailing,
      ],
    ),
  );

  Widget _empty(String text) => Card(
    color: AppTheme.goldSoft.withValues(alpha: 0.45),
    child: Padding(
      padding: const EdgeInsets.all(18),
      child: Row(
        children: [
          const Icon(Icons.music_note_outlined, size: 26),
          const SizedBox(width: 12),
          Expanded(
            child: Text(text, style: Theme.of(context).textTheme.bodyLarge),
          ),
        ],
      ),
    ),
  );

  Widget _songCard(MusicItem item) => Card(
    clipBehavior: Clip.antiAlias,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: _artwork(item, fit: BoxFit.cover)),
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 8, 8, 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                ),
              ),
              Text(
                item.artist.isEmpty ? 'Artist not entered' : item.artist,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              Row(
                children: [
                  IconButton(
                    tooltip: 'Play on YouTube',
                    onPressed: () => _play(item),
                    icon: const Icon(Icons.play_circle_outline),
                  ),
                  IconButton(
                    tooltip: _library.likedVideoIds.contains(item.videoId)
                        ? 'Unlike song'
                        : 'Like song',
                    onPressed: () => _toggleLike(item),
                    icon: Icon(
                      _library.likedVideoIds.contains(item.videoId)
                          ? Icons.favorite
                          : Icons.favorite_border,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Add to playlist',
                    onPressed: () => _addToPlaylist(item),
                    icon: const Icon(Icons.playlist_add),
                  ),
                  IconButton(
                    tooltip: 'Share with',
                    onPressed: () => _shareWith(item),
                    icon: const Icon(Icons.share_outlined),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    ),
  );


  Widget _songRow(MusicItem item) => Card(
    child: ListTile(
      leading: SizedBox(
        width: 52,
        height: 52,
        child: _artwork(item, fit: BoxFit.cover),
      ),
      title: Text(item.title),
      subtitle: Text(item.artist),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: _library.likedVideoIds.contains(item.videoId)
                ? 'Unlike song'
                : 'Like song',
            onPressed: () => _toggleLike(item),
            icon: Icon(
              _library.likedVideoIds.contains(item.videoId)
                  ? Icons.favorite
                  : Icons.favorite_border,
            ),
          ),
          IconButton(
            tooltip: 'Share with',
            onPressed: () => _shareWith(item),
            icon: const Icon(Icons.share_outlined),
          ),
          IconButton(
            tooltip: 'Play on YouTube',
            onPressed: () => _play(item),
            icon: const Icon(Icons.play_arrow),
          ),
        ],
      ),
    ),
  );

  Widget _musicWithPeople() {
    final grouped = <String, List<MusicItem>>{};
    final groupedById = <String, List<MusicItem>>{};
    for (final intent in _library.shareIntents) {
      if (intent['direction'] == 'incoming') continue;
      if (intent['direction'] == 'outgoing_group') {
        if (intent['status'] != 'user_confirmed_sent') continue;
        final groupId = intent['group_id'] as String?;
        final videoId = intent['video_id'] as String?;
        final item = videoId == null ? null : _item(videoId);
        if (groupId == null || item == null) continue;
        final songs = groupedById.putIfAbsent(groupId, () => []);
        if (!songs.any((song) => song.videoId == item.videoId)) songs.add(item);
        continue;
      }
      final contactName = intent['contact_name'] as String?;
      final videoId = intent['video_id'] as String?;
      final item = videoId == null ? null : _item(videoId);
      if (contactName == null || item == null) continue;
      final songs = grouped.putIfAbsent(contactName, () => []);
      if (!songs.any((song) => song.videoId == item.videoId)) songs.add(item);
    }
    if (grouped.isEmpty && groupedById.isEmpty) {
      return _empty(
        widget.contacts.isEmpty
            ? 'Add people in My Contacts. Songs I share with them will appear here.'
            : 'Songs I share with my people will appear here.',
      );
    }
    return Column(
      children: [
        for (final entry in grouped.entries.take(3))
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Songs I Shared with ${_contactLabel(entry.key)}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  for (final item in entry.value)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(item.artist),
                      trailing: IconButton(
                        tooltip: 'Play on YouTube',
                        onPressed: () => _play(item),
                        icon: const Icon(Icons.play_arrow),
                      ),
                    ),
                ],
              ),
            ),
          ),
        for (final group in _library.groups.where(
          (item) => groupedById.containsKey(item.id),
        ))
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Songs I Shared with ${group.name}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  for (final item
                      in groupedById[group.id] ?? const <MusicItem>[])
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: const Text('You confirmed sharing this song.'),
                      trailing: IconButton(
                        tooltip: 'Play on YouTube',
                        onPressed: () => _play(item),
                        icon: const Icon(Icons.play_arrow),
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _incomingMusic() {
    final incoming = _library.shareIntents
        .where((intent) => intent['direction'] == 'incoming')
        .toList();
    if (incoming.isEmpty) {
      return _empty('Songs I save from a shared link will appear here.');
    }
    return Column(
      children: [
        for (final intent in incoming)
          if (_item(intent['video_id'] as String? ?? '') case final item?)
            Card(
              child: ListTile(
                title: Text(item.title),
                subtitle: Text(
                  intent['contact_name'] is String
                      ? 'Shared by ${_contactLabel(intent['contact_name'] as String)}'
                      : 'Saved from a link',
                ),
                trailing: IconButton(
                  tooltip: 'Play on YouTube',
                  onPressed: () => _play(item),
                  icon: const Icon(Icons.play_arrow),
                ),
              ),
            ),
      ],
    );
  }

  String _contactLabel(String name) {
    final contact = widget.contacts
        .where((item) => item.name == name)
        .firstOrNull;
    if (contact == null ||
        !contact.relationshipConfirmed ||
        contact.relationship.trim().isEmpty) {
      return name;
    }
    return '$name (${contact.relationship})';
  }

  Widget _artwork(MusicItem item, {required BoxFit fit}) => Image.network(
    item.thumbnailUrl,
    fit: fit,
    errorBuilder: (_, __, ___) => const ColoredBox(
      color: AppTheme.peach,
      child: Center(child: Icon(Icons.music_note_outlined, size: 32)),
    ),
  );

  Widget _playlistArtwork(List<MusicItem> songs) => ClipRRect(
    borderRadius: BorderRadius.circular(12),
    child: AspectRatio(
      aspectRatio: 1,
      child: songs.isEmpty
          ? const ColoredBox(
              color: AppTheme.goldSoft,
              child: Center(child: Icon(Icons.music_note_outlined, size: 42)),
            )
          : GridView.builder(
              padding: EdgeInsets.zero,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: 4,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 2,
                mainAxisSpacing: 2,
              ),
              itemBuilder: (context, index) => index < songs.length
                  ? _artwork(songs[index], fit: BoxFit.cover)
                  : const ColoredBox(
                      color: AppTheme.goldSoft,
                      child: Center(child: Icon(Icons.music_note_outlined)),
                    ),
            ),
    ),
  );

  Widget _playlistCard(MusicPlaylist playlist) {
    final songs = playlist.videoIds.map(_item).whereType<MusicItem>().toList();
    final isLikedSongs = playlist.name.trim().toLowerCase() == 'liked songs';
    if (playlist.isFavorite || isLikedSongs) {
      return _featuredPlaylistCard(playlist, songs);
    }
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (playlist.isFavorite)
                  IconButton(
                    tooltip: 'Refresh favorite songs',
                    onPressed: _searching
                        ? null
                        : () => _refreshFavoritePlaylist(),
                    icon: const Icon(Icons.refresh),
                  ),
                if (!playlist.isFavorite && !isLikedSongs)
                  PopupMenuButton<String>(
                    tooltip: 'Playlist options',
                    onSelected: (value) {
                      if (value == 'rename') _renamePlaylist(playlist);
                      if (value == 'delete') {
                        _update(
                          _library.copyWith(
                            playlists: _library.playlists
                                .where((p) => p.id != playlist.id)
                                .toList(),
                          ),
                        );
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'rename', child: Text('Rename')),
                      PopupMenuItem(value: 'delete', child: Text('Delete')),
                    ],
                  ),
              ],
            ),
            Expanded(
              child: Center(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final artworkSize =
                        constraints.maxWidth.clamp(72.0, 124.0).toDouble();
                    return SizedBox.square(
                      dimension: artworkSize,
                      child: _playlistArtwork(songs),
                    );
                  },
                ),
              ),
            ),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                playlist.name,
                maxLines: 1,
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Text(
              playlist.isFavorite
                  ? '${songs.length} songs · ${playlist.lastRefreshedAt == null ? 'Not refreshed yet' : 'Refreshed ${_dateLabel(playlist.lastRefreshedAt!)}'}'
                  : '${songs.length} songs',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            Expanded(
              child: songs.isEmpty
                  ? const SizedBox.shrink()
                  : ListView(
                      children: [
                        for (final item in songs)
                          ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                              item.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            onTap: () => _play(item),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: 'Share with',
                                  visualDensity: VisualDensity.compact,
                                  constraints: const BoxConstraints.tightFor(
                                    width: 32,
                                    height: 32,
                                  ),
                                  onPressed: () => _shareWith(item),
                                  icon: const Icon(
                                    Icons.share_outlined,
                                    size: 18,
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Remove from playlist',
                                  visualDensity: VisualDensity.compact,
                                  constraints: const BoxConstraints.tightFor(
                                    width: 32,
                                    height: 32,
                                  ),
                                  onPressed: () =>
                                      _removeFromPlaylist(playlist, item),
                                  icon: const Icon(
                                    Icons.remove_circle_outline,
                                    size: 18,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _featuredPlaylistCard(MusicPlaylist playlist, List<MusicItem> songs) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AspectRatio(
            aspectRatio: 1,
            child: _playlistArtwork(songs),
          ),
          const SizedBox(height: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  playlist.name,
                  maxLines: 1,
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      playlist.description.isEmpty
                          ? '${songs.length} songs'
                          : playlist.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        color: AppTheme.ink.withValues(alpha: 0.78),
                      ),
                    ),
                  ),
                  if (playlist.isFavorite)
                    IconButton(
                      tooltip: 'Refresh favorite songs',
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints.tightFor(
                        width: 32,
                        height: 32,
                      ),
                      padding: EdgeInsets.zero,
                      onPressed: _searching
                          ? null
                          : () => _refreshFavoritePlaylist(),
                      icon: const Icon(Icons.refresh, size: 20),
                    ),
                ],
              ),
            ],
          ),
        ],
      );
}
