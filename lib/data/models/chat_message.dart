class ChatMessage {
  final int id;
  final int sessionId;
  final String text;
  final bool isUser;
  final int timestamp;
  final bool isInterrupted;

  const ChatMessage({
    this.id = 0,
    required this.sessionId,
    required this.text,
    required this.isUser,
    required this.timestamp,
    this.isInterrupted = false,
  });

  Map<String, dynamic> toMap() {
    return {
      if (id > 0) 'id': id,
      'sessionId': sessionId,
      'text': text,
      'isUser': isUser ? 1 : 0,
      'timestamp': timestamp,
      'isInterrupted': isInterrupted ? 1 : 0,
    };
  }

  factory ChatMessage.fromMap(Map<String, dynamic> map) {
    return ChatMessage(
      id: map['id'] as int? ?? 0,
      sessionId: map['sessionId'] as int? ?? 0,
      text: map['text'] as String? ?? '',
      isUser: (map['isUser'] as int? ?? 1) == 1,
      timestamp: map['timestamp'] as int? ?? 0,
      isInterrupted: (map['isInterrupted'] as int? ?? 0) == 1,
    );
  }

  ChatMessage copyWith({
    int? id,
    int? sessionId,
    String? text,
    bool? isUser,
    int? timestamp,
    bool? isInterrupted,
  }) {
    return ChatMessage(
      id: id ?? this.id,
      sessionId: sessionId ?? this.sessionId,
      text: text ?? this.text,
      isUser: isUser ?? this.isUser,
      timestamp: timestamp ?? this.timestamp,
      isInterrupted: isInterrupted ?? this.isInterrupted,
    );
  }
}

class ChatScrollPosition {
  final int index;
  final int offset;
  final bool isAtBottom;

  const ChatScrollPosition({
    this.index = 0,
    this.offset = 0,
    this.isAtBottom = true,
  });
}

class ChatSession {
  final int id;
  final int questionId;
  final String? title;
  final int createdAt;
  final int lastScrollIndex;
  final int lastScrollOffset;
  final bool lastScrollAtBottom;

  const ChatSession({
    this.id = 0,
    required this.questionId,
    this.title,
    required this.createdAt,
    this.lastScrollIndex = 0,
    this.lastScrollOffset = 0,
    this.lastScrollAtBottom = true,
  });

  Map<String, dynamic> toMap() {
    return {
      if (id > 0) 'id': id,
      'questionId': questionId,
      'title': title,
      'createdAt': createdAt,
      'lastScrollIndex': lastScrollIndex,
      'lastScrollOffset': lastScrollOffset,
      'lastScrollAtBottom': lastScrollAtBottom ? 1 : 0,
    };
  }

  factory ChatSession.fromMap(Map<String, dynamic> map) {
    return ChatSession(
      id: map['id'] as int? ?? 0,
      questionId: map['questionId'] as int? ?? 0,
      title: map['title'] as String?,
      createdAt: map['createdAt'] as int? ?? 0,
      lastScrollIndex: map['lastScrollIndex'] as int? ?? 0,
      lastScrollOffset: map['lastScrollOffset'] as int? ?? 0,
      lastScrollAtBottom: (map['lastScrollAtBottom'] as int? ?? 1) == 1,
    );
  }

  ChatSession copyWith({
    int? id,
    int? questionId,
    String? title,
    int? createdAt,
    int? lastScrollIndex,
    int? lastScrollOffset,
    bool? lastScrollAtBottom,
  }) {
    return ChatSession(
      id: id ?? this.id,
      questionId: questionId ?? this.questionId,
      title: title ?? this.title,
      createdAt: createdAt ?? this.createdAt,
      lastScrollIndex: lastScrollIndex ?? this.lastScrollIndex,
      lastScrollOffset: lastScrollOffset ?? this.lastScrollOffset,
      lastScrollAtBottom: lastScrollAtBottom ?? this.lastScrollAtBottom,
    );
  }
}
