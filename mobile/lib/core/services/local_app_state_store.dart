import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class LocalAppState {
  const LocalAppState({
    this.isGuest = false,
    this.setupComplete = false,
    this.displayName = '',
    this.languageCode = 'en',
    this.birthday,
  });

  final bool isGuest;
  final bool setupComplete;
  final String displayName;
  final String languageCode;
  final DateTime? birthday;
}

class LocalAppStateStore {
  LocalAppStateStore({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'smriti.local_app_state.v1';
  final FlutterSecureStorage _storage;

  Future<LocalAppState> load() async {
    try {
      final raw = await _storage.read(key: _key);
      if (raw == null) return const LocalAppState();
      final json = jsonDecode(raw) as Map;
      return LocalAppState(
        isGuest: json['is_guest'] as bool? ?? false,
        setupComplete: json['setup_complete'] as bool? ?? false,
        displayName: json['display_name'] as String? ?? '',
        languageCode: json['language_code'] as String? ?? 'en',
        birthday: DateTime.tryParse(json['birthday'] as String? ?? ''),
      );
    } catch (_) {
      return const LocalAppState();
    }
  }

  Future<void> save(LocalAppState value) async {
    await _storage.write(
      key: _key,
      value: jsonEncode({
        'is_guest': value.isGuest,
        'setup_complete': value.setupComplete,
        'display_name': value.displayName,
        'language_code': value.languageCode,
        'birthday': value.birthday?.toIso8601String(),
      }),
    );
  }
}
