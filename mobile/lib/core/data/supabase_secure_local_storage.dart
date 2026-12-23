import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Supabase refresh tokens are stored in Keychain/Keystore on native targets
/// and encrypted browser storage on web, not in plain preferences.
class SupabaseSecureLocalStorage extends LocalStorage {
  const SupabaseSecureLocalStorage({required this.persistSessionKey});

  final String persistSessionKey;
  static const _storage = FlutterSecureStorage();

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> hasAccessToken() async =>
      (await accessToken())?.isNotEmpty ?? false;

  @override
  Future<String?> accessToken() => _storage.read(key: persistSessionKey);

  @override
  Future<void> removePersistedSession() =>
      _storage.delete(key: persistSessionKey);

  @override
  Future<void> persistSession(String persistSessionString) => _storage.write(
        key: persistSessionKey,
        value: persistSessionString,
      );
}
