import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../data/supabase_runtime.dart';
import '../models/music_library.dart';
import '../models/music_intent.dart';

/// Offline-first music metadata storage. Video audio is never downloaded.
class MusicRepository {
  MusicRepository({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const _uuid = Uuid();
  final FlutterSecureStorage _storage;
  final Map<String, String> _memoryFallback = {};

  String get _key =>
      'smriti.music.v1.${SupabaseRuntime.client?.auth.currentUser?.id ?? 'local'}';
  SupabaseClient? get _client => SupabaseRuntime.client;

  Future<MusicLibrarySnapshot> load() async {
    try {
      final value = await _storage.read(key: _key) ?? _memoryFallback[_key];
      final localSnapshot = value == null
          ? MusicLibrarySnapshot(
              playlists: [
                MusicPlaylist(
                  id: _uuid.v4(),
                  name: 'My Favorite Songs',
                  description: 'Songs I enjoy, brought together in one place.',
                  isFavorite: true,
                ),
              ],
            )
          : MusicLibrarySnapshot.fromJson(
              Map<String, Object?>.from(jsonDecode(value) as Map),
            );
      final client = _client;
      final user = client?.auth.currentUser;
      if (client == null || user == null) return localSnapshot;
      try {
        final row = await client
            .from('music_library_snapshots')
            .select('state')
            .eq('owner_id', user.id)
            .maybeSingle();
        if (row == null) {
          await save(localSnapshot);
          return localSnapshot;
        }
        final state = row['state'];
        if (state is Map) {
          final cloudSnapshot = MusicLibrarySnapshot.fromJson(
            Map<String, Object?>.from(state),
          );
          final merged = _merge(localSnapshot, cloudSnapshot);
          await save(merged);
          return merged;
        }
      } catch (_) {
        // Keep local data available when the music table is not deployed/offline.
      }
      return localSnapshot;
    } catch (_) {
      return const MusicLibrarySnapshot();
    }
  }

  Future<void> save(MusicLibrarySnapshot snapshot) async {
    final value = jsonEncode(snapshot.toJson());
    _memoryFallback[_key] = value;
    try {
      await _storage.write(key: _key, value: value);
    } catch (_) {
      // Keep the current session usable when secure storage is unavailable.
    }
    final client = _client;
    final user = client?.auth.currentUser;
    if (client != null && user != null) {
      try {
        await client.from('music_library_snapshots').upsert({
          'owner_id': user.id,
          'state': snapshot.toJson(),
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        });
      } catch (_) {
        // Local state remains usable when cloud sync is not configured.
      }
    }
  }

  Future<void> migrateGuestDataToCurrentAccount() async {
    if (_client?.auth.currentUser == null) return;
    const guestKey = 'smriti.music.v1.local';
    String? raw;
    try {
      raw = await _storage.read(key: guestKey) ?? _memoryFallback[guestKey];
    } catch (_) {
      raw = _memoryFallback[guestKey];
    }
    if (raw == null || raw.isEmpty) return;
    try {
      final guest = MusicLibrarySnapshot.fromJson(
        Map<String, Object?>.from(jsonDecode(raw) as Map),
      );
      final account = await load();
      await save(_merge(guest, account));
    } catch (_) {
      // Preserve the local guest library if the account copy cannot be saved.
    }
  }

  MusicLibrarySnapshot _merge(
    MusicLibrarySnapshot local,
    MusicLibrarySnapshot cloud,
  ) {
    final items = <String, MusicItem>{
      for (final item in local.items) item.videoId: item,
      for (final item in cloud.items) item.videoId: item,
    };
    final playlists = <String, MusicPlaylist>{
      for (final playlist in local.playlists) playlist.id: playlist,
      for (final playlist in cloud.playlists) playlist.id: playlist,
    };
    final favoritePlaylists = playlists.values
        .where((playlist) => playlist.isFavorite)
        .toList();
    if (favoritePlaylists.length > 1) {
      final canonical = favoritePlaylists.first;
      final ids = <String>{
        for (final playlist in favoritePlaylists) ...playlist.videoIds,
      };
      for (final playlist in favoritePlaylists.skip(1)) {
        playlists.remove(playlist.id);
      }
      playlists[canonical.id] = canonical.copyWith(
        videoIds: ids.toList(),
        updatedAt: DateTime.now(),
      );
    }
    final playedAt = {...local.playedAtByVideoId};
    for (final entry in cloud.playedAtByVideoId.entries) {
      final current = playedAt[entry.key];
      if (current == null || entry.value.isAfter(current)) {
        playedAt[entry.key] = entry.value;
      }
    }
    final recentIds = playedAt.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final shareRows = <String, Map<String, Object?>>{};
    for (final row in [...local.shareIntents, ...cloud.shareIntents]) {
      final key = [
        row['direction'],
        row['video_id'],
        row['contact_name'],
        row['status'],
        row['created_at'],
      ].join('|');
      shareRows[key] = row;
    }
    final signals = <String, MusicIntent>{};
    for (final event in [...local.events, ...cloud.events]) {
      final key = [
        event.eventType,
        event.value,
        event.videoId,
        event.createdAt,
      ].join('|');
      signals[key] = event;
    }
    final orderedEvents = signals.values.toList()
      ..sort(
        (a, b) =>
            (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0)),
      );
    return MusicLibrarySnapshot(
      items: items.values.toList(),
      playlists: playlists.values.toList(),
      likedVideoIds: {...local.likedVideoIds, ...cloud.likedVideoIds},
      preferences: [
        ...local.preferences,
        ...cloud.preferences.where(
          (entry) => !local.preferences.any(
            (value) => value.toLowerCase() == entry.toLowerCase(),
          ),
        ),
      ],
      shareIntents: shareRows.values.toList(),
      playedAtByVideoId: playedAt,
      recentVideoIds: recentIds.map((entry) => entry.key).take(30).toList(),
      events: orderedEvents.take(200).toList(),
      groups: {
        for (final group in [...local.groups, ...cloud.groups]) group.id: group,
      }.values.toList(),
      spotifyLink: cloud.spotifyLink ?? local.spotifyLink,
    );
  }
}
