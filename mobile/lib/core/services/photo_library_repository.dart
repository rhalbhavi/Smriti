import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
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
    this.people = const [],
  });

  final String id;
  final String name;
  final DateTime addedAt;
  final String? localPath;
  final String? storagePath;
  final String? albumId;
  final List<String> people;

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'added_at': addedAt.toIso8601String(),
        'local_path': localPath,
        'storage_path': storagePath,
        'album_id': albumId,
        'people': people,
      };

  factory PhotoAsset.fromJson(Map<String, Object?> json) => PhotoAsset(
        id: json['id'] as String? ?? const Uuid().v4(),
        name: json['name'] as String? ?? 'Photo',
        addedAt: DateTime.tryParse(json['added_at'] as String? ?? '') ??
            DateTime.now(),
        localPath: json['local_path'] as String?,
        storagePath: json['storage_path'] as String?,
        albumId: json['album_id'] as String?,
        people:
            (json['people'] as List? ?? const []).whereType<String>().toList(),
      );
}

class PhotoAlbum {
  const PhotoAlbum({required this.id, required this.title});
  final String id;
  final String title;
  Map<String, Object?> toJson() => {'id': id, 'title': title};
  factory PhotoAlbum.fromJson(Map<String, Object?> json) => PhotoAlbum(
      id: json['id'] as String? ?? const Uuid().v4(),
      title: json['title'] as String? ?? 'Album');
}

class PhotoAssetConflict {
  const PhotoAssetConflict(
      {required this.id, required this.local, required this.remote});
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
            Map<String, Object?>.from(json['local'] as Map)),
        remote: PhotoAsset.fromJson(
            Map<String, Object?>.from(json['remote'] as Map)),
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
      bool enabled, PhotoLibrarySnapshot snapshot) async {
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
          .select('id,storage_path,caption,captured_date,created_at')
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
      final albumByPhoto = <String, String>{
        for (final row in albumLinks)
          row['photo_id'] as String: row['album_id'] as String,
      };
      final peopleByPhoto = <String, List<String>>{};
      for (final row in personLinks) {
        (peopleByPhoto[row['photo_id'] as String] ??= [])
            .add(row['display_name'] as String);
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
          addedAt: DateTime.tryParse(row['captured_date'] as String? ?? '') ??
              DateTime.tryParse(row['created_at'] as String? ?? '') ??
              DateTime.now(),
          localPath: localById[id]?.localPath,
          storagePath: path,
          albumId: albumByPhoto[id],
          people: syncPeople
              ? peopleByPhoto[id] ?? const []
              : localById[id]?.people ?? const [],
        );
        final localPhoto = localById[id];
        if (local.needsSync &&
            localPhoto != null &&
            _differentPhoto(localPhoto, remote)) {
          conflicts[id] =
              PhotoAssetConflict(id: id, local: localPhoto, remote: remote);
        }
        remotePhotos.add(
            local.needsSync && localById[id] != null ? localById[id]! : remote);
      }
      final albumRows = await client
          .from('albums')
          .select('id,title')
          .eq('owner_id', user.id);
      final remoteAlbums = [
        for (final raw in albumRows)
          PhotoAlbum(id: raw['id'] as String, title: raw['title'] as String),
      ];
      final albums = local.needsSync
          ? <String, PhotoAlbum>{
              for (final album in remoteAlbums) album.id: album,
              for (final album in local.albums) album.id: album,
            }.values.toList()
          : remoteAlbums;
      local = PhotoLibrarySnapshot(
          photos: local.needsSync
              ? <String, PhotoAsset>{
                  for (final photo in remotePhotos) photo.id: photo,
                  for (final photo in local.photos) photo.id: photo,
                }.values.toList()
              : remotePhotos,
          albums: albums,
          needsSync: local.needsSync,
          conflicts: conflicts.values.toList());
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
      a.people.toSet().difference(b.people.toSet()).isNotEmpty ||
      b.people.toSet().difference(a.people.toSet()).isNotEmpty;

  Future<Uint8List?> readBytes(PhotoAsset asset) async {
    final local = await readLocalPhoto(asset.localPath);
    if (local != null) return local;
    final client = _client;
    if (client == null || asset.storagePath == null) return null;
    try {
      final bytes = await client.storage
          .from('smriti-photos')
          .download(asset.storagePath!);
      final path = await saveLocalPhoto(asset.id, bytes);
      if (path != null) {
        final local = await _loadLocal();
        await _saveLocal(PhotoLibrarySnapshot(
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
                      people: item.people,
                    )
                  : item,
          ],
          albums: local.albums,
          needsSync: local.needsSync,
          conflicts: local.conflicts,
        ));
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

  Future<PhotoAsset> addPhoto(
      {required String name, required Uint8List bytes}) async {
    final id = _uuid.v4();
    final localPath = await saveLocalPhoto(id, bytes);
    final storagePath = await _upload(id, name, bytes);
    return PhotoAsset(
        id: id,
        name: name,
        addedAt: DateTime.now(),
        localPath: localPath,
        storagePath: storagePath);
  }

  Future<PhotoAlbum> createAlbum(String title) async {
    return PhotoAlbum(id: _uuid.v4(), title: title);
  }

  Future<void> save(PhotoLibrarySnapshot snapshot) async {
    await _saveLocal(PhotoLibrarySnapshot(
      photos: snapshot.photos,
      albums: snapshot.albums,
      needsSync: true,
      conflicts: snapshot.conflicts,
    ));
    final client = _client;
    final user = client?.auth.currentUser;
    if (client == null || user == null) return;
    final syncPeople = await confirmedPeopleSyncEnabled;
    final syncedPhotos = <PhotoAsset>[];
    for (final album in snapshot.albums) {
      await client.from('albums').upsert({
        'id': album.id,
        'owner_id': user.id,
        'title': album.title,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });
    }
    for (final original in snapshot.photos) {
      var photo = original;
      if (photo.storagePath == null) {
        final bytes = await readLocalPhoto(photo.localPath);
        if (bytes == null) {
          syncedPhotos.add(photo);
          continue;
        }
        final storagePath = await _upload(photo.id, photo.name, bytes);
        if (storagePath == null) {
          syncedPhotos.add(photo);
          continue;
        }
        photo = PhotoAsset(
          id: photo.id,
          name: photo.name,
          addedAt: photo.addedAt,
          localPath: photo.localPath,
          storagePath: storagePath,
          albumId: photo.albumId,
          people: photo.people,
        );
      }
      syncedPhotos.add(photo);
      await client
          .from('photo_assets')
          .update({'caption': photo.name})
          .eq('owner_id', user.id)
          .eq('id', photo.id);
      await client
          .from('album_photos')
          .delete()
          .eq('owner_id', user.id)
          .eq('photo_id', photo.id);
      if (photo.albumId != null) {
        await client.from('album_photos').insert({
          'owner_id': user.id,
          'album_id': photo.albumId,
          'photo_id': photo.id,
        });
      }
      if (syncPeople) {
        await client
            .from('confirmed_photo_people')
            .delete()
            .eq('owner_id', user.id)
            .eq('photo_id', photo.id);
        for (final name in photo.people) {
          await client.from('confirmed_photo_people').upsert({
            'owner_id': user.id,
            'photo_id': photo.id,
            'display_name': name,
          });
        }
      }
    }
    await _saveLocal(PhotoLibrarySnapshot(
      photos: syncedPhotos,
      albums: snapshot.albums,
      needsSync: syncedPhotos.any((photo) => photo.storagePath == null),
      conflicts: snapshot.conflicts,
    ));
  }

  Future<String?> _upload(String id, String name, Uint8List bytes) async {
    final client = _client;
    final user = client?.auth.currentUser;
    if (client == null || user == null) return null;
    final lower = name.toLowerCase();
    final extension = lower.endsWith('.png')
        ? 'png'
        : lower.endsWith('.webp')
            ? 'webp'
            : lower.endsWith('.heic')
                ? 'heic'
                : 'jpg';
    final type = switch (extension) {
      'png' => 'image/png',
      'webp' => 'image/webp',
      'heic' => 'image/heic',
      _ => 'image/jpeg',
    };
    final storagePath = '${user.id}/$id.$extension';
    try {
      await client.storage.from('smriti-photos').uploadBinary(
            storagePath,
            bytes,
            fileOptions: FileOptions(contentType: type, upsert: true),
          );
      await client.from('photo_assets').upsert({
        'id': id,
        'owner_id': user.id,
        'storage_path': storagePath,
        'caption': name,
        'created_at': DateTime.now().toUtc().toIso8601String(),
      });
      return storagePath;
    } catch (_) {
      return null;
    }
  }

  Future<void> deleteAlbum(String id) async {
    final client = _client;
    final user = client?.auth.currentUser;
    if (client == null || user == null) return;
    await client.from('albums').delete().eq('owner_id', user.id).eq('id', id);
  }

  Future<void> migrateGuestDataToCurrentAccount() async {
    if (_client?.auth.currentUser == null) return;
    final guestPeopleOptIn =
        await _readRaw('smriti.photos.v1.local.confirmed_people_sync');
    if (guestPeopleOptIn == 'true') {
      _fallback[_peopleOptInKey] = 'true';
      try {
        await _storage.write(key: _peopleOptInKey, value: 'true');
      } catch (_) {}
    }
    final guestRaw = await _readRaw('smriti.photos.v1.local');
    if (guestRaw == null) return;
    try {
      final json = Map<String, Object?>.from(jsonDecode(guestRaw) as Map);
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
            .map((item) =>
                PhotoAssetConflict.fromJson(Map<String, Object?>.from(item)))
            .toList(),
      );
      final account = await load();
      final photos = <String, PhotoAsset>{
        for (final item in guest.photos) item.id: item,
        for (final item in account.photos) item.id: item,
      };
      final albums = <String, PhotoAlbum>{
        for (final item in guest.albums) item.id: item,
        for (final item in account.albums) item.id: item,
      };
      await save(PhotoLibrarySnapshot(
          photos: photos.values.toList(),
          albums: albums.values.toList(),
          conflicts: [...guest.conflicts, ...account.conflicts]));
    } catch (_) {
      // Keep guest source data intact if migration cannot be decoded or synced.
    }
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
            .map((item) =>
                PhotoAssetConflict.fromJson(Map<String, Object?>.from(item)))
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
