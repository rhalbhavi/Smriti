import 'package:uuid/uuid.dart';

/// One user-approved detail stored separately from conversation transcripts.
class PersonalMemory {
  PersonalMemory({
    required this.topic,
    required this.content,
    String? id,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) : id = id ?? const Uuid().v4(),
       createdAt = createdAt ?? DateTime.now(),
       updatedAt = updatedAt ?? DateTime.now();

  final String id;
  final String topic;
  final String content;
  final DateTime createdAt;
  final DateTime updatedAt;

  PersonalMemory copyWith({
    String? topic,
    String? content,
    DateTime? updatedAt,
  }) => PersonalMemory(
    id: id,
    topic: topic ?? this.topic,
    content: content ?? this.content,
    createdAt: createdAt,
    updatedAt: updatedAt ?? DateTime.now(),
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'topic': topic,
    'content': content,
    'created_at': createdAt.toIso8601String(),
    'updated_at': updatedAt.toIso8601String(),
  };

  factory PersonalMemory.fromJson(Map<String, Object?> json) => PersonalMemory(
    id: json['id'] as String? ?? '',
    topic: json['topic'] as String? ?? 'other',
    content: json['content'] as String? ?? '',
    createdAt: DateTime.tryParse(json['created_at'] as String? ?? ''),
    updatedAt: DateTime.tryParse(json['updated_at'] as String? ?? ''),
  );
}
