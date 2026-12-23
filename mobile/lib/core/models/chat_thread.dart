import 'package:uuid/uuid.dart';

class ChatMessage {
  const ChatMessage({required this.isUser, required this.text});

  final bool isUser;
  final String text;

  Map<String, Object?> toJson() => {'is_user': isUser, 'text': text};

  factory ChatMessage.fromJson(Map<String, Object?> json) => ChatMessage(
        isUser: json['is_user'] as bool? ?? false,
        text: json['text'] as String? ?? '',
      );
}

class ChatThread {
  ChatThread({
    required this.id,
    required this.title,
    List<ChatMessage>? messages,
    String? syncId,
    DateTime? createdAt,
    DateTime? updatedAt,
  })  : messages = messages ?? [],
        syncId = syncId ?? const Uuid().v4(),
        createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? DateTime.now();

  final int id;
  final String title;
  final List<ChatMessage> messages;
  final String syncId;
  final DateTime createdAt;
  DateTime updatedAt;

  Map<String, Object?> toJson() => {
        'sync_id': syncId,
        'title': title,
        'messages': messages.map((item) => item.toJson()).toList(),
        'created_at': createdAt.toIso8601String(),
        'updated_at': updatedAt.toIso8601String(),
      };

  factory ChatThread.fromJson(Map<String, Object?> json, {required int id}) =>
      ChatThread(
        id: id,
        syncId: json['sync_id'] as String?,
        title: json['title'] as String? ?? '',
        messages: (json['messages'] as List? ?? const [])
            .whereType<Map>()
            .map(
                (item) => ChatMessage.fromJson(Map<String, Object?>.from(item)))
            .toList(),
        createdAt: DateTime.tryParse(json['created_at'] as String? ?? ''),
        updatedAt: DateTime.tryParse(json['updated_at'] as String? ?? ''),
      );
}
