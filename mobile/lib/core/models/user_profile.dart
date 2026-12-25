import 'package:flutter/foundation.dart';

@immutable
class UserProfile {
  const UserProfile({
    required this.id,
    this.displayName = '',
    this.avatarPath,
    this.birthday,
    this.preferredLanguage = 'en',
    this.timeZone = 'UTC',
    this.voicePreferences = const {},
    this.accessibilityPreferences = const {},
    this.setupCompleted = false,
    this.accountMode = 'regular',
    this.updatedAt,
  });

  final String id;
  final String displayName;
  final String? avatarPath;
  final DateTime? birthday;
  final String preferredLanguage;
  final String timeZone;
  final Map<String, Object?> voicePreferences;
  final Map<String, Object?> accessibilityPreferences;
  final bool setupCompleted;
  final String accountMode;
  final DateTime? updatedAt;

  UserProfile copyWith({
    String? displayName,
    String? avatarPath,
    DateTime? birthday,
    bool clearBirthday = false,
    String? preferredLanguage,
    String? timeZone,
    Map<String, Object?>? voicePreferences,
    Map<String, Object?>? accessibilityPreferences,
    bool? setupCompleted,
    String? accountMode,
    DateTime? updatedAt,
  }) =>
      UserProfile(
        id: id,
        displayName: displayName ?? this.displayName,
        avatarPath: avatarPath ?? this.avatarPath,
        birthday: clearBirthday ? null : birthday ?? this.birthday,
        preferredLanguage: preferredLanguage ?? this.preferredLanguage,
        timeZone: timeZone ?? this.timeZone,
        voicePreferences: voicePreferences ?? this.voicePreferences,
        accessibilityPreferences:
            accessibilityPreferences ?? this.accessibilityPreferences,
        setupCompleted: setupCompleted ?? this.setupCompleted,
        accountMode: accountMode ?? this.accountMode,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'display_name': displayName,
        'avatar_path': avatarPath,
        'birthday': birthday?.toIso8601String(),
        'preferred_language': preferredLanguage,
        'time_zone': timeZone,
        'voice_preferences': voicePreferences,
        'accessibility_preferences': accessibilityPreferences,
        'setup_completed': setupCompleted,
        'account_mode': accountMode,
        'updated_at': updatedAt?.toIso8601String(),
      };

  factory UserProfile.fromJson(Map<String, Object?> json) => UserProfile(
        id: json['id'] as String? ?? '',
        displayName: json['display_name'] as String? ?? '',
        avatarPath: json['avatar_path'] as String?,
        birthday: DateTime.tryParse(json['birthday'] as String? ?? ''),
        preferredLanguage: json['preferred_language'] as String? ?? 'en',
        timeZone: json['time_zone'] as String? ?? 'UTC',
        voicePreferences:
            Map<String, Object?>.from(json['voice_preferences'] as Map? ?? {}),
        accessibilityPreferences: Map<String, Object?>.from(
            json['accessibility_preferences'] as Map? ?? {}),
        setupCompleted: json['setup_completed'] as bool? ?? false,
        accountMode: json['account_mode'] as String? ?? 'regular',
        updatedAt: DateTime.tryParse(json['updated_at'] as String? ?? ''),
      );
}
