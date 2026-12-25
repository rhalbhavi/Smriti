import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class LocalAppState {
  const LocalAppState({
    this.setupComplete = false,
    this.languageSelected = false,
    this.displayName = '',
    this.languageCode = 'en',
    this.birthday,
    this.textScale = 1,
    this.locationEnabled = true,
    this.isGuest = false,
    this.accountMode = 'regular',
    this.pendingSignupMode,
    this.pendingSignupStartedAt,
  });

  final bool setupComplete;
  final bool languageSelected;
  final String displayName;
  final String languageCode;
  final DateTime? birthday;
  final double textScale;
  final bool locationEnabled;
  final bool isGuest;
  final String accountMode;
  final String? pendingSignupMode;
  final DateTime? pendingSignupStartedAt;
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
        setupComplete: json['setup_complete'] as bool? ?? false,
        languageSelected:
            json['language_selected'] as bool? ??
            (json['setup_complete'] as bool? ?? false),
        displayName: json['display_name'] as String? ?? '',
        languageCode: json['language_code'] as String? ?? 'en',
        birthday: DateTime.tryParse(json['birthday'] as String? ?? ''),
        textScale: (json['text_scale'] as num? ?? 1).toDouble().clamp(0.8, 1.5),
        locationEnabled: json['location_enabled'] as bool? ?? true,
        isGuest: json['is_guest'] as bool? ?? false,
        accountMode: json['account_mode'] as String? ?? 'regular',
        pendingSignupMode: json['pending_signup_mode'] as String?,
        pendingSignupStartedAt: DateTime.tryParse(
          json['pending_signup_started_at'] as String? ?? '',
        ),
      );
    } catch (_) {
      return const LocalAppState();
    }
  }

  Future<void> save(LocalAppState value) async {
    await _storage.write(
      key: _key,
      value: jsonEncode({
        'setup_complete': value.setupComplete,
        'language_selected': value.languageSelected,
        'display_name': value.displayName,
        'language_code': value.languageCode,
        'birthday': value.birthday?.toIso8601String(),
        'text_scale': value.textScale,
        'location_enabled': value.locationEnabled,
        'is_guest': value.isGuest,
        'account_mode': value.accountMode,
        'pending_signup_mode': value.pendingSignupMode,
        'pending_signup_started_at': value.pendingSignupStartedAt
            ?.toIso8601String(),
      }),
    );
  }
}
