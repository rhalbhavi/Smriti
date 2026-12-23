import 'package:flutter/foundation.dart';

@immutable
class MusicIntent {
  const MusicIntent({
    required this.eventType,
    required this.value,
    this.source = 'chat',
    this.videoId,
    this.createdAt,
  });

  final String eventType;
  final String value;
  final String source;
  final String? videoId;
  final DateTime? createdAt;

  Map<String, Object?> toJson() => {
        'event_type': eventType,
        'value': value,
        'source': source,
        'video_id': videoId,
        'created_at': createdAt?.toIso8601String(),
      };

  factory MusicIntent.fromJson(Map<String, Object?> json) => MusicIntent(
        eventType: json['event_type'] as String? ?? '',
        value: json['value'] as String? ?? '',
        source: json['source'] as String? ?? 'chat',
        videoId: json['video_id'] as String?,
        createdAt: DateTime.tryParse(json['created_at'] as String? ?? ''),
      );
}
