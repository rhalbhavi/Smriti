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
  final DateTime? updatedAt;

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
        updatedAt: DateTime.tryParse(json['updated_at'] as String? ?? ''),
      );
}
