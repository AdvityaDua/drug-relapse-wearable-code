class ChatMessage {
  final int? id;
  final String role;
  final String content;
  final DateTime? createdAt;

  ChatMessage({
    this.id,
    required this.role,
    required this.content,
    this.createdAt,
  });

  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    return ChatMessage(
      id: json['id'] as int?,
      role: json['role'] as String? ?? 'user',
      content: json['content'] as String? ?? '',
      createdAt: json['created_at'] != null 
          ? DateTime.tryParse(json['created_at'] as String) 
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'role': role,
      'content': content,
      if (createdAt != null) 'created_at': createdAt!.toIso8601String(),
    };
  }
}

class ChatConversation {
  final int id;
  final String title;
  final int messageCount;
  final DateTime? updatedAt;
  final DateTime? createdAt;
  final List<ChatMessage> messages;

  ChatConversation({
    required this.id,
    required this.title,
    this.messageCount = 0,
    this.updatedAt,
    this.createdAt,
    this.messages = const [],
  });

  factory ChatConversation.fromJson(Map<String, dynamic> json) {
    var messagesList = json['messages'] as List?;
    List<ChatMessage> parsedMessages = [];
    if (messagesList != null) {
      parsedMessages = messagesList
          .map((m) => ChatMessage.fromJson(m as Map<String, dynamic>))
          .toList();
    }

    return ChatConversation(
      id: json['id'] as int? ?? 0,
      title: json['title'] as String? ?? 'New Chat',
      messageCount: json['message_count'] as int? ?? parsedMessages.length,
      updatedAt: json['updated_at'] != null 
          ? DateTime.tryParse(json['updated_at'] as String) 
          : null,
      createdAt: json['created_at'] != null 
          ? DateTime.tryParse(json['created_at'] as String) 
          : null,
      messages: parsedMessages,
    );
  }
}
