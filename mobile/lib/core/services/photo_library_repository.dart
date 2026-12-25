import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../data/supabase_runtime.dart';
import 'photo_file_store.dart';

class PhotoAsset {
  const PhotoAsset({
    required this.id,
    required this.name,
    required this.addedAt,
    this.localPath,
    this.storagePath,
    this.albumId,
    this.albumIds = const [],
    this.people = const [],
    this.mediaType = 'image',
    this.isFavorite = false,
    this.capturedAt,
    this.sourceAssetId,
  });

  final String id;
  final String name;
  final DateTime addedAt;
  final String? localPath;
  final String? storagePath;
  final String? albumId;
  final List<String> albumIds;
  final List<String> people;
  final String mediaType;
  final bool isFavorite;
  final DateTime? capturedAt;
  final String? sourceAssetId;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'added_at': addedAt.toIso8601String(),
    'local_path': localPath,
    'storage_path': storagePath,
    'album_id': albumId,
    'album_ids': albumIds.isEmpty && albumId != null ? [albumId] : albumIds,
    'people': people,
    'media_type': mediaType,
    'is_favorite': isFavorite,
    'captured_at': capturedAt?.toIso8601String(),
    'source_asset_id': sourceAssetId,
  };

  factory PhotoAsset.fromJson(Map<String, Object?> json) => PhotoAsset(
    id: json['id'] as String? ?? const Uuid().v4(),
    name: json['name'] as String? ?? 'Photo',
    addedAt:
        DateTime.tryParse(json['added_at'] as String? ?? '') ?? DateTime.now(),
    localPath: json['local_path'] as String?,
    storagePath: json['storage_path'] as String?,
    albumId: json['album_id'] as String?,
    albumIds: (json['album_ids'] as List? ?? [json['album_id']])
        .whereType<String>()
        .toList(),
    people: (json['people'] as List? ?? const []).whereType<String>().toList(),
    mediaType: json['media_type'] as String? ?? 'image',
    isFavorite: json['is_favorite'] as bool? ?? false,
    capturedAt: DateTime.tryParse(json['captured_at'] as String? ?? ''),
    sourceAssetId: json['source_asset_id'] as String?,
  );
}

class PhotoAlbum {
  const PhotoAlbum({
    required this.id,
    required this.title,
    this.description = '',
    this.coverPhotoId,
    this.isFavorite = false,
  });
  final String id;
  final String title;
  final String description;
  final String? coverPhotoId;
  final bool isFavorite;
  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'description': description,
    'cover_photo_id': coverPhotoId,
    'is_favorite': isFavorite,
  };
  factory PhotoAlbum.fromJson(Map<String, Object?> json) => PhotoAlbum(
    id: json['id'] as String? ?? const Uuid().v4(),
    title: json['title'] as String? ?? 'Album',
    description: json['description'] as String? ?? '',
    coverPhotoId: json['cover_photo_id'] as String?,
    isFavorite: json['is_favorite'] as bool? ?? false,
  );
}

class PhotoAssetConflict {
  const PhotoAssetConflict({
    required this.id,
    required this.local,
    required this.remote,
  });
  final String id;
  final PhotoAsset local;
  final PhotoAsset remote;
  Map<String, Object?> toJson() => {
    'id': id,
    'local': local.toJson(),
    'remote': remote.toJson(),
  };
  factory PhotoAssetConflict.fromJson(Map<String, Object?> json) =>
      PhotoAssetConflict(
        id: json['id'] as String? ?? '',
        local: PhotoAsset.fromJson(
          Map<String, Object?>.from(json['local'] as Map),
        ),
        remote: PhotoAsset.fromJson(
          Map<String, Object?>.from(json['remote'] as Map),
        ),
      );
}

class PhotoLibrarySnapshot {
  const PhotoLibrarySnapshot({
    this.photos = const [],
    this.albums = const [],
    this.needsSync = false,
    this.conflicts = const [],
  });
  final List<PhotoAsset> photos;
  final List<PhotoAlbum> albums;
  final bool needsSync;
  final List<PhotoAssetConflict> conflicts;
}

/// Stores metadata locally and media in native app files or browser IndexedDB.
/// Signed-in users also upload media and metadata to their own Supabase rows.
class PhotoLibraryRepository {
  PhotoLibraryRepository({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();
  static const _uuid = Uuid();
  final FlutterSecureStorage _storage;
  final Map<String, String> _fallback = {};
  SupabaseClient? get _client => SupabaseRuntime.client;
  String get _ownerId => _client?.auth.currentUser?.id ?? 'local';
  String get _key => 'smriti.photos.v1.$_ownerId';
  String get _peopleOptInKey => '$_key.confirmed_people_sync';

  Future<bool> get confirmedPeopleSyncEnabled async {
    try {
      final value = await _storage.read(key: _peopleOptInKey);
      return value == 'true' || _fallback[_peopleOptInKey] == 'true';
    } catch (_) {
      return _fallback[_peopleOptInKey] == 'true';
    }
  }

  Future<void> setConfirmedPeopleSyncEnabled(
    bool enabled,
    PhotoLibrarySnapshot snapshot,
  ) async {
    _fallback[_peopleOptInKey] = enabled.toString();
    try {
      await _storage.write(key: _peopleOptInKey, value: enabled.toString());
    } catch (_) {}
    final client = _client;
    final user = client?.auth.currentUser;
    if (client == null || user == null) return;
    if (enabled) {
      await save(snapshot);
    } else {
      await client
          .from('confirmed_photo_people')
          .delete()
          .eq('owner_id', user.id);
    }
  }

  Future<PhotoLibrarySnapshot> load() async {
    var local = await _loadLocal();
    final client = _client;
    final user = client?.auth.currentUser;
    if (client == null || user == null) return local;
    try {
      final rows = await client
          .from('photo_assets')
          .select(
            'id,storage_path,caption,captured_date,created_at,media_type,is_favorite',
          )
          .eq('owner_id', user.id)
          .order('created_at');
      final photoIds = rows.map((row) => row['id'] as String).toList();
      final syncPeople = await confirmedPeopleSyncEnabled;
      final albumLinks = photoIds.isEmpty
          ? <dynamic>[]
          : await client
                .from('album_photos')
                .select('photo_id,album_id')
                .eq('owner_id', user.id)
                .inFilter('photo_id', photoIds);
      final personLinks = !syncPeople || photoIds.isEmpty
          ? <dynamic>[]
          : await client
                .from('confirmed_photo_people')
                .select('photo_id,display_name')
                .eq('owner_id', user.id)
                .inFilter('photo_id', photoIds);
      final albumsByPhoto = <String, List<String>>{};
      for (final row in albumLinks) {
        (albumsByPhoto[row['photo_id'] as String] ??= []).add(
          row['album_id'] as String,
        );
      }
      final peopleByPhoto = <String, List<String>>{};
      for (final row in personLinks) {
        (peopleByPhoto[row['photo_id'] as String] ??= []).add(
          row['display_name'] as String,
        );
      }
      final localById = {for (final photo in local.photos) photo.id: photo};
      final remotePhotos = <PhotoAsset>[];
      final conflicts = <String, PhotoAssetConflict>{
        for (final item in local.conflicts) item.id: item,
      };
      for (final raw in rows) {
        final row = Map<String, Object?>.from(raw);
        final id = row['id'] as String;
        final path = row['storage_path'] as String;
        final remote = PhotoAsset(
          id: id,
          name: row['caption'] as String? ?? 'Photo',
          addedAt:
              DateTime.tryParse(row['captured_date'] as String? ?? '') ??
              DateTime.tryParse(row['created_at'] as String? ?? '') ??
              DateTime.now(),
          localPath: localById[id]?.localPath,
          storagePath: path,
          albumId: albumsByPhoto[id]?.firstOrNull,
          albumIds: albumsByPhoto[id] ?? const [],
          people: syncPeople
              ? peopleByPhoto[id] ?? const []
              : localById[id]?.people ?? const [],
          mediaType: row['media_type'] as String? ?? 'image',
          isFavorite: row['is_favorite'] as bool? ?? false,
          capturedAt: DateTime.tryParse(row['captured_date'] as String? ?? ''),
        );
        final localPhoto = localById[id];
        if (local.needsSync &&
            localPhoto != null &&
            _differentPhoto(localPhoto, remote)) {
          conflicts[id] = PhotoAssetConflict(
            id: id,
            local: localPhoto,
            remote: remote,
          );
        }
        remotePhotos.add(
          local.needsSync && localById[id] != null ? localById[id]! : remote,
        );
      }
      final albumRows = await client
          .from('albums')
          .select('id,title,description,cover_photo_id,is_favorite')
          .eq('owner_id', user.id);
      final remoteAlbums = [
        for (final raw in albumRows)
          PhotoAlbum(
            id: raw['id'] as String,
            title: raw['title'] as String,
            description: raw['description'] as String? ?? '',
            coverPhotoId: raw['cover_photo_id'] as String?,
            isFavorite: raw['is_favorite'] as bool? ?? false,
          ),
      ];
      final albums = <String, PhotoAlbum>{
        for (final album in remoteAlbums) album.id: album,
        for (final album in local.albums) album.id: album,
      }.values.toList();
      local = PhotoLibrarySnapshot(
        photos: <String, PhotoAsset>{
          for (final photo in remotePhotos) photo.id: photo,
          for (final photo in local.photos) photo.id: photo,
        }.values.toList(),
        albums: albums,
        needsSync: local.needsSync,
        conflicts: conflicts.values.toList(),
      );
      await _saveLocal(local);
      if (local.needsSync && local.conflicts.isEmpty) await save(local);
    } catch (_) {
      // Keep offline metadata available when Supabase cannot be reached.
    }
    return local;
  }

  bool _differentPhoto(PhotoAsset a, PhotoAsset b) =>
      a.name != b.name ||
      a.albumId != b.albumId ||
      a.albumIds.toSet().difference(b.albumIds.toSet()).isNotEmpty ||
      b.albumIds.toSet().difference(a.albumIds.toSet()).isNotEmpty ||
      a.people.toSet().difference(b.people.toSet()).isNotEmpty ||
      b.people.toSet().difference(a.people.toSet()).isNotEmpty;

  Future<Uint8List?> readBytes(PhotoAsset asset) async {
    final local = await readLocalPhoto(asset.localPath);
    if (local != null) return local;
    if (asset.sourceAssetId != null) {
      try {
        final deviceAsset = await AssetEntity.fromId(asset.sourceAssetId!);
        return deviceAsset?.thumbnailDataWithSize(
          const ThumbnailSize(512, 512),
          quality: 78,
        );
      } catch (_) {
        return null;
      }
    }
    final client = _client;
    if (client == null || asset.storagePath == null) return null;
    try {
      final bytes = await client.storage
          .from('smriti-photos')
          .download(asset.storagePath!);
      final path = await saveLocalPhoto(
        asset.id,
        bytes,
        extension: _extensionFor(asset.name, asset.mediaType),
      );
      if (path != null) {
        final local = await _loadLocal();
        await _saveLocal(
          PhotoLibrarySnapshot(
            photos: [
              for (final item in local.photos)
                item.id == asset.id
                    ? PhotoAsset(
                        id: item.id,
                        name: item.name,
                        addedAt: item.addedAt,
                        localPath: path,
                        storagePath: item.storagePath,
                        albumId: item.albumId,
                        albumIds: item.albumIds,
                        people: item.people,
                        mediaType: item.mediaType,
                        isFavorite: item.isFavorite,
                        capturedAt: item.capturedAt,
                      )
                    : item,
            ],
            albums: local.albums,
            needsSync: local.needsSync,
            conflicts: local.conflicts,
          ),
        );
      }
      return bytes;
    } catch (_) {
      return null;
    }
  }

  Future<Uint8List?> downloadRemoteBytes(PhotoAsset asset) async {
    final client = _client;
    if (client == null || asset.storagePath == null) return null;
    try {
      return await client.storage
          .from('smriti-photos')
          .download(asset.storagePath!);
    } catch (_) {
      return null;
    }
  }

  Future<PhotoAsset> addPhoto({
    required String name,
    required Uint8List bytes,
    String mediaType = 'image',
    DateTime? capturedAt,
  }) async {
    final id = _uuid.v4();
    final extension = _extensionFor(name, mediaType);
    final localPath = await saveLocalPhoto(id, bytes, extension: extension);
    return PhotoAsset(
      id: id,
      name: name,
      addedAt: DateTime.now(),
      localPath: localPath,
      storagePath: null,
      mediaType: mediaType,
      capturedAt: capturedAt,
    );
  }

  Future<PhotoAlbum> createAlbum(String title) async {
    return PhotoAlbum(id: _uuid.v4(), title: title);
  }

  Future<void> save(PhotoLibrarySnapshot snapshot) async {
    await _saveLocal(
      PhotoLibrarySnapshot(
        photos: snapshot.photos,
        albums: snapshot.albums,
        needsSync: false,
        conflicts: snapshot.conflicts,
      ),
    );
  }

  String _extensionFor(String name, String mediaType) {
    final ext = name.split('.').last.toLowerCase();
    const allowed = {'jpg', 'jpeg', 'png', 'webp', 'heic', 'mp4', 'mov'};
    if (allowed.contains(ext)) return ext == 'jpeg' ? 'jpg' : ext;
    return mediaType == 'video' ? 'mp4' : 'jpg';
  }

  Future<void> deleteAlbum(String id) async {
    final client = _client;
    final user = client?.auth.currentUser;
    if (client == null || user == null) return;
    await client.from('albums').delete().eq('owner_id', user.id).eq('id', id);
  }

  /// Copies guest-selected media and metadata into the authenticated account.
  /// Device-library references are not uploaded; only media already imported
  /// into Smriti's local library is considered.
  Future<void> migrateGuestDataToCurrentAccount() async {
    final client = _client;
    final user = client?.auth.currentUser;
    if (client == null || user == null) return;
    final guestOptIn = await _readRaw(
      'smriti.photos.v1.local.confirmed_people_sync',
    );
    if (guestOptIn == 'true') {
      _fallback[_peopleOptInKey] = 'true';
      try {
        await _storage.write(key: _peopleOptInKey, value: 'true');
      } catch (_) {}
    }
    final raw = await _readRaw('smriti.photos.v1.local');
    if (raw == null || raw.isEmpty) return;
    try {
      final json = Map<String, Object?>.from(jsonDecode(raw) as Map);
      final guest = PhotoLibrarySnapshot(
        photos: (json['photos'] as List? ?? const [])
            .whereType<Map>()
            .map((item) => PhotoAsset.fromJson(Map<String, Object?>.from(item)))
            .toList(),
        albums: (json['albums'] as List? ?? const [])
            .whereType<Map>()
            .map((item) => PhotoAlbum.fromJson(Map<String, Object?>.from(item)))
            .toList(),
        conflicts: (json['conflicts'] as List? ?? const [])
            .whereType<Map>()
            .map(
              (item) =>
                  PhotoAssetConflict.fromJson(Map<String, Object?>.from(item)),
            )
            .toList(),
      );
      final account = await load();
      final mergedPhotos = <String, PhotoAsset>{
        for (final photo in guest.photos) photo.id: photo,
        for (final photo in account.photos) photo.id: photo,
      };
      final mergedAlbums = <String, PhotoAlbum>{
        for (final album in guest.albums) album.id: album,
        for (final album in account.albums) album.id: album,
      };
      final uploaded = <String, PhotoAsset>{...mergedPhotos};
      for (final photo in guest.photos) {
        if (photo.sourceAssetId != null ||
            photo.localPath == null ||
            photo.storagePath != null) {
          continue;
        }
        final bytes = await readLocalPhoto(photo.localPath);
        if (bytes == null) continue;
        final extension = _extensionFor(photo.name, photo.mediaType);
        final contentType = switch (extension) {
          'png' => 'image/png',
          'webp' => 'image/webp',
          'heic' => 'image/heic',
          'mp4' => 'video/mp4',
          'mov' => 'video/quicktime',
          _ => 'image/jpeg',
        };
        final storagePath = '${user.id}/${photo.id}.$extension';
        try {
          await client.storage
              .from('smriti-photos')
              .uploadBinary(
                storagePath,
                bytes,
                fileOptions: FileOptions(
                  contentType: contentType,
                  upsert: true,
                ),
              );
          await client.from('photo_assets').upsert({
            'id': photo.id,
            'owner_id': user.id,
            'storage_path': storagePath,
            'caption': photo.name,
            'captured_date': photo.capturedAt?.toIso8601String(),
            'media_type': photo.mediaType,
            'is_favorite': photo.isFavorite,
            'file_size': bytes.length,
            'mime_type': contentType,
          });
          uploaded[photo.id] = PhotoAsset(
            id: photo.id,
            name: photo.name,
            addedAt: photo.addedAt,
            localPath: photo.localPath,
            storagePath: storagePath,
            albumId: photo.albumId,
            albumIds: photo.albumIds,
            people: photo.people,
            mediaType: photo.mediaType,
            isFavorite: photo.isFavorite,
            capturedAt: photo.capturedAt,
          );
        } catch (_) {
          // Keep the local imported media available if upload is unavailable.
        }
      }
      for (final album in mergedAlbums.values) {
        try {
          await client.from('albums').upsert({
            'id': album.id,
            'owner_id': user.id,
            'title': album.title,
            'description': album.description,
            'cover_photo_id': uploaded[album.coverPhotoId]?.storagePath == null
                ? null
                : album.coverPhotoId,
            'is_favorite': album.isFavorite,
          });
        } catch (_) {
          // Keep the local album if its optional cover cannot sync.
        }
      }
      for (final photo in uploaded.values.where(
        (item) => item.storagePath != null,
      )) {
        final albumIds = photo.albumIds.isEmpty && photo.albumId != null
            ? [photo.albumId!]
            : photo.albumIds;
        for (final albumId in albumIds) {
          await client.from('album_photos').upsert({
            'owner_id': user.id,
            'album_id': albumId,
            'photo_id': photo.id,
          });
        }
      }
      if (guestOptIn == 'true') {
        final peopleRows = [
          for (final photo in uploaded.values)
            if (photo.storagePath != null)
              for (final person in photo.people)
                {
                  'owner_id': user.id,
                  'photo_id': photo.id,
                  'display_name': person,
                },
        ];
        if (peopleRows.isNotEmpty) {
          await client.from('confirmed_photo_people').upsert(peopleRows);
        }
      }
      await _saveLocal(
        PhotoLibrarySnapshot(
          photos: uploaded.values.toList(),
          albums: mergedAlbums.values.toList(),
          conflicts: [...guest.conflicts, ...account.conflicts],
        ),
      );
    } catch (_) {
      // Leave guest storage intact when the account copy cannot be completed.
    }
  }

  /// Removes the Smriti copy and its private cloud object, never the source file.
  Future<void> removePhoto(PhotoAsset asset) async {
    final client = _client;
    final user = client?.auth.currentUser;
    if (client != null && user != null) {
      if (asset.storagePath != null) {
        await client.storage.from('smriti-photos').remove([asset.storagePath!]);
      }
      await client
          .from('photo_assets')
          .delete()
          .eq('owner_id', user.id)
          .eq('id', asset.id);
    }
    await deleteLocalPhoto(asset.localPath);
    final local = await _loadLocal();
    await _saveLocal(
      PhotoLibrarySnapshot(
        photos: local.photos.where((photo) => photo.id != asset.id).toList(),
        albums: local.albums,
        needsSync: local.needsSync,
        conflicts: local.conflicts
            .where((conflict) => conflict.id != asset.id)
            .toList(),
      ),
    );
  }

  Future<PhotoLibrarySnapshot> _loadLocal() async {
    final raw = await _readRaw(_key);
    if (raw == null) return const PhotoLibrarySnapshot();
    try {
      final json = Map<String, Object?>.from(jsonDecode(raw) as Map);
      return PhotoLibrarySnapshot(
        photos: (json['photos'] as List? ?? const [])
            .whereType<Map>()
            .map((item) => PhotoAsset.fromJson(Map<String, Object?>.from(item)))
            .toList(),
        albums: (json['albums'] as List? ?? const [])
            .whereType<Map>()
            .map((item) => PhotoAlbum.fromJson(Map<String, Object?>.from(item)))
            .toList(),
        needsSync: json['needs_sync'] as bool? ?? false,
        conflicts: (json['conflicts'] as List? ?? const [])
            .whereType<Map>()
            .map(
              (item) =>
                  PhotoAssetConflict.fromJson(Map<String, Object?>.from(item)),
            )
            .toList(),
      );
    } catch (_) {
      return const PhotoLibrarySnapshot();
    }
  }

  Future<void> _saveLocal(PhotoLibrarySnapshot value) async {
    final raw = jsonEncode({
      'photos': value.photos.map((photo) => photo.toJson()).toList(),
      'albums': value.albums.map((album) => album.toJson()).toList(),
      'needs_sync': value.needsSync,
      'conflicts': value.conflicts.map((item) => item.toJson()).toList(),
    });
    _fallback[_key] = raw;
    try {
      await _storage.write(key: _key, value: raw);
    } catch (_) {}
  }

  Future<String?> _readRaw(String key) async {
    try {
      return await _storage.read(key: key) ?? _fallback[key];
    } catch (_) {
      return _fallback[key];
    }
  }
}
