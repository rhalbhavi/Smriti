class ChatMessage {
  const ChatMessage({required this.isUser, required this.text});

  final bool isUser;
  final String text;
}

class ChatThread {
  ChatThread({
    required this.id,
    required this.title,
    List<ChatMessage>? messages,
  }) : messages = messages ?? [];

  final int id;
  final String title;
  final List<ChatMessage> messages;
}
