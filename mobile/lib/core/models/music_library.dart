import 'package:flutter/foundation.dart';

import 'music_intent.dart';

@immutable
class MusicItem {
  const MusicItem({
    required this.videoId,
    required this.title,
    this.artist = '',
    this.thumbnailUrl = '',
    this.language = '',
    this.genre = '',
    this.durationSeconds,
    this.addedAt,
  });

  final String videoId;
  final String title;
  final String artist;
  final String thumbnailUrl;
  final String language;
  final String genre;
  final int? durationSeconds;
  final DateTime? addedAt;

  String get videoUrl => 'https://www.youtube.com/watch?v=$videoId';

  MusicItem copyWithAddedAt(DateTime value) => MusicItem(
    videoId: videoId,
    title: title,
    artist: artist,
    thumbnailUrl: thumbnailUrl,
    language: language,
    genre: genre,
    durationSeconds: durationSeconds,
    addedAt: value,
  );

  Map<String, Object?> toJson() => {
    'video_id': videoId,
    'title': title,
    'artist': artist,
    'thumbnail_url': thumbnailUrl,
    'language': language,
    'genre': genre,
    'duration_seconds': durationSeconds,
    'added_at': addedAt?.toIso8601String(),
  };

  factory MusicItem.fromJson(Map<String, Object?> json) => MusicItem(
    videoId: json['video_id'] as String? ?? '',
    title: json['title'] as String? ?? '',
    artist: json['artist'] as String? ?? '',
    thumbnailUrl: json['thumbnail_url'] as String? ?? '',
    language: json['language'] as String? ?? '',
    genre: json['genre'] as String? ?? '',
    durationSeconds: json['duration_seconds'] as int?,
    addedAt: DateTime.tryParse(json['added_at'] as String? ?? ''),
  );
}

@immutable
class MusicPlaylist {
  const MusicPlaylist({
    required this.id,
    required this.name,
    this.description = '',
    this.isFavorite = false,
    this.videoIds = const [],
    this.autoRecommendedVideoIds = const [],
    this.updatedAt,
    this.lastRefreshedAt,
  });

  final String id;
  final String name;
  final String description;
  final bool isFavorite;
  final List<String> videoIds;

  /// IDs placed by the weekly preference refresh, kept separate so manual
  /// playlist entries survive the next refresh.
  final List<String> autoRecommendedVideoIds;
  final DateTime? updatedAt;
  final DateTime? lastRefreshedAt;

  MusicPlaylist copyWith({
    String? name,
    String? description,
    List<String>? videoIds,
    List<String>? autoRecommendedVideoIds,
    DateTime? updatedAt,
    DateTime? lastRefreshedAt,
  }) => MusicPlaylist(
    id: id,
    name: name ?? this.name,
    description: description ?? this.description,
    isFavorite: isFavorite,
    videoIds: videoIds ?? this.videoIds,
    autoRecommendedVideoIds:
        autoRecommendedVideoIds ?? this.autoRecommendedVideoIds,
    updatedAt: updatedAt ?? this.updatedAt,
    lastRefreshedAt: lastRefreshedAt ?? this.lastRefreshedAt,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'description': description,
    'is_favorite': isFavorite,
    'video_ids': videoIds,
    'auto_recommended_video_ids': autoRecommendedVideoIds,
    'updated_at': updatedAt?.toIso8601String(),
    'last_refreshed_at': lastRefreshedAt?.toIso8601String(),
  };

  factory MusicPlaylist.fromJson(Map<String, Object?> json) => MusicPlaylist(
    id: json['id'] as String? ?? '',
    name: json['name'] as String? ?? '',
    description: json['description'] as String? ?? '',
    isFavorite: json['is_favorite'] as bool? ?? false,
    videoIds: (json['video_ids'] as List? ?? const []).cast<String>(),
    autoRecommendedVideoIds:
        (json['auto_recommended_video_ids'] as List? ?? const [])
            .cast<String>(),
    updatedAt: DateTime.tryParse(json['updated_at'] as String? ?? ''),
    lastRefreshedAt: DateTime.tryParse(
      json['last_refreshed_at'] as String? ?? '',
    ),
  );
}

@immutable
class MusicGroup {
  const MusicGroup({required this.id, required this.name});
  final String id;
  final String name;

  Map<String, Object?> toJson() => {'id': id, 'name': name};

  factory MusicGroup.fromJson(Map<String, Object?> json) => MusicGroup(
    id: json['id'] as String? ?? '',
    name: json['name'] as String? ?? '',
  );
}

@immutable
class MusicLibrarySnapshot {
  const MusicLibrarySnapshot({
    this.items = const [],
    this.playlists = const [],
    this.likedVideoIds = const {},
    this.preferences = const [],
    this.shareIntents = const [],
    this.recentVideoIds = const [],
    this.playedAtByVideoId = const {},
    this.events = const [],
    this.groups = const [],
    this.spotifyLink,
  });

  final List<MusicItem> items;
  final List<MusicPlaylist> playlists;
  final Set<String> likedVideoIds;
  final List<String> preferences;

  /// These are local records of initiated sharing handoffs, not delivery receipts.
  final List<Map<String, Object?>> shareIntents;
  final List<String> recentVideoIds;
  final Map<String, DateTime> playedAtByVideoId;
  final List<MusicIntent> events;
  final List<MusicGroup> groups;

  /// Optional Spotify profile, playlist, album, artist, or track URI/URL.
  /// Playback is handed to the official Spotify app or website.
  final String? spotifyLink;

  MusicLibrarySnapshot copyWith({
    List<MusicItem>? items,
    List<MusicPlaylist>? playlists,
    Set<String>? likedVideoIds,
    List<String>? preferences,
    List<Map<String, Object?>>? shareIntents,
    List<String>? recentVideoIds,
    Map<String, DateTime>? playedAtByVideoId,
    List<MusicIntent>? events,
    List<MusicGroup>? groups,
    String? spotifyLink,
    bool clearSpotifyLink = false,
  }) => MusicLibrarySnapshot(
    items: items ?? this.items,
    playlists: playlists ?? this.playlists,
    likedVideoIds: likedVideoIds ?? this.likedVideoIds,
    preferences: preferences ?? this.preferences,
    shareIntents: shareIntents ?? this.shareIntents,
    recentVideoIds: recentVideoIds ?? this.recentVideoIds,
    playedAtByVideoId: playedAtByVideoId ?? this.playedAtByVideoId,
    events: events ?? this.events,
    groups: groups ?? this.groups,
    spotifyLink: clearSpotifyLink ? null : spotifyLink ?? this.spotifyLink,
  );

  Map<String, Object?> toJson() => {
    'items': items.map((item) => item.toJson()).toList(),
    'playlists': playlists.map((item) => item.toJson()).toList(),
    'liked_video_ids': likedVideoIds.toList(),
    'preferences': preferences,
    'share_intents': shareIntents,
    'recent_video_ids': recentVideoIds,
    'played_at_by_video_id': {
      for (final entry in playedAtByVideoId.entries)
        entry.key: entry.value.toIso8601String(),
    },
    'events': events.map((event) => event.toJson()).toList(),
    'groups': groups.map((group) => group.toJson()).toList(),
    'spotify_link': spotifyLink,
  };

  factory MusicLibrarySnapshot.fromJson(
    Map<String, Object?> json,
  ) => MusicLibrarySnapshot(
    items: (json['items'] as List? ?? const [])
        .whereType<Map>()
        .map((row) => MusicItem.fromJson(Map<String, Object?>.from(row)))
        .toList(),
    playlists: (json['playlists'] as List? ?? const [])
        .whereType<Map>()
        .map((row) => MusicPlaylist.fromJson(Map<String, Object?>.from(row)))
        .toList(),
    likedVideoIds: (json['liked_video_ids'] as List? ?? const [])
        .cast<String>()
        .toSet(),
    preferences: (json['preferences'] as List? ?? const []).cast<String>(),
    shareIntents: (json['share_intents'] as List? ?? const [])
        .whereType<Map>()
        .map((row) => Map<String, Object?>.from(row))
        .toList(),
    recentVideoIds: (json['recent_video_ids'] as List? ?? const [])
        .cast<String>(),
    playedAtByVideoId: (json['played_at_by_video_id'] as Map? ?? const {}).map(
      (key, value) => MapEntry(
        key as String,
        DateTime.tryParse(value as String? ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0),
      ),
    ),
    events: (json['events'] as List? ?? const [])
        .whereType<Map>()
        .map((row) => MusicIntent.fromJson(Map<String, Object?>.from(row)))
        .toList(),
    groups: (json['groups'] as List? ?? const [])
        .whereType<Map>()
        .map((row) => MusicGroup.fromJson(Map<String, Object?>.from(row)))
        .toList(),
    spotifyLink: json['spotify_link'] as String?,
  );
}
