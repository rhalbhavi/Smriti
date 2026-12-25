import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../data/supabase_runtime.dart';
import '../models/user_profile.dart';

class ProfileRepository {
  static const _uuid = Uuid();
  static const _storage = FlutterSecureStorage();
  SupabaseClient get _client => SupabaseRuntime.client!;

  Future<UserProfile> loadOrCreate(User user) async {
    try {
      final row = await _client
          .from('profiles')
          .select()
          .eq('id', user.id)
          .maybeSingle();
      if (row != null) {
        final profile = UserProfile.fromJson(Map<String, Object?>.from(row));
        final cached = await _cached(user.id);
        if (cached != null &&
            (cached.updatedAt?.isAfter(profile.updatedAt ?? DateTime(0)) ??
                false)) {
          await _writeRemote(cached);
          return cached;
        }
        await _cache(profile);
        return profile;
      }

      final cached = await _cached(user.id);
      if (cached != null) {
        await _writeRemote(cached);
        return cached;
      }

      // OAuth metadata is only used to fill an empty first-run profile.
      final metadataName = [
        user.userMetadata?['full_name'],
        user.userMetadata?['name'],
      ].whereType<String>().map((value) => value.trim()).firstWhere(
            (value) => value.isNotEmpty,
            orElse: () => '',
          );
      final timeZone = await _localTimeZone();
      final inserted = await _client
          .from('profiles')
          .insert({
            'id': user.id,
            'display_name': metadataName,
            'preferred_language': 'en',
            'time_zone': timeZone,
            'setup_completed': false,
          })
          .select()
          .single();
      final profile = UserProfile.fromJson(Map<String, Object?>.from(inserted));
      await _cache(profile);
      return profile;
    } catch (_) {
      final cached = await _cached(user.id);
      if (cached != null) return cached;
      rethrow;
    }
  }

  Future<UserProfile> completeSetup({
    required UserProfile current,
    required String displayName,
    required String language,
    DateTime? birthday,
  }) async {
    final timeZone = await _localTimeZone();
    final profile = current.copyWith(
      displayName: displayName.trim(),
      birthday: birthday,
      clearBirthday: birthday == null,
      preferredLanguage: language,
      timeZone: timeZone,
      setupCompleted: true,
      updatedAt: DateTime.now().toUtc(),
    );
    await _cache(profile);
    try {
      return await _writeRemote(profile);
    } catch (_) {
      return profile;
    }
  }

  Future<UserProfile> updateBasics({
    required UserProfile current,
    String? displayName,
    DateTime? birthday,
    bool clearBirthday = false,
    String? language,
    Map<String, Object?>? voicePreferences,
    Map<String, Object?>? accessibilityPreferences,
    String? accountMode,
  }) async {
    final profile = current.copyWith(
      displayName: displayName,
      birthday: birthday,
      clearBirthday: clearBirthday,
      preferredLanguage: language,
      voicePreferences: voicePreferences,
      accessibilityPreferences: accessibilityPreferences,
      accountMode: accountMode,
      updatedAt: DateTime.now().toUtc(),
    );
    await _cache(profile);
    try {
      return await _writeRemote(profile);
    } catch (_) {
      return profile;
    }
  }

  Future<UserProfile> uploadAvatar({
    required UserProfile current,
    required Uint8List bytes,
    required String extension,
    required String contentType,
  }) async {
    final safeExtension =
        extension.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    final path = '${current.id}/${_uuid.v4()}.$safeExtension';
    await _client.storage.from('smriti-avatars').uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: contentType, upsert: false),
        );
    final previous = current.avatarPath;
    final row = await _client
        .from('profiles')
        .update({
          'avatar_path': path,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', current.id)
        .select()
        .single();
    if (previous != null && previous != path) {
      try {
        await _client.storage.from('smriti-avatars').remove([previous]);
      } catch (_) {
        // The new private avatar is already saved; old media can be cleaned up later.
      }
    }
    return UserProfile.fromJson(Map<String, Object?>.from(row));
  }

  Future<String?> signedAvatarUrl(UserProfile profile) async {
    final path = profile.avatarPath;
    if (path == null || path.isEmpty) return null;
    try {
      return await _client.storage
          .from('smriti-avatars')
          .createSignedUrl(path, 3600);
    } catch (_) {
      return null;
    }
  }

  Future<UserProfile?> _cached(String id) async {
    try {
      final raw = await _storage.read(key: 'smriti.profile.v1.$id');
      if (raw == null) return null;
      final profile = UserProfile.fromJson(
          Map<String, Object?>.from(jsonDecode(raw) as Map));
      return profile.id == id ? profile : null;
    } catch (_) {
      return null;
    }
  }

  Future<UserProfile> _writeRemote(UserProfile profile) async {
    final row = await _client
        .from('profiles')
        .upsert({
          ...profile.toJson(),
          'birthday':
              profile.birthday == null ? null : _dateOnly(profile.birthday!),
          'updated_at':
              (profile.updatedAt ?? DateTime.now()).toUtc().toIso8601String(),
        })
        .select()
        .single();
    final saved = UserProfile.fromJson(Map<String, Object?>.from(row));
    await _cache(saved);
    return saved;
  }

  Future<void> _cache(UserProfile profile) => _storage.write(
        key: 'smriti.profile.v1.${profile.id}',
        value: jsonEncode(profile.toJson()),
      );

  Future<String> _localTimeZone() async {
    try {
      return (await FlutterTimezone.getLocalTimezone()).identifier;
    } catch (_) {
      return 'UTC';
    }
  }

  String _dateOnly(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
}
