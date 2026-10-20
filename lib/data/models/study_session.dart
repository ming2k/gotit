class StudySession {
  final int id;
  final int bookId;
  final String mode;
  final int startTime;
  final int lastActiveTime;
  final int currentIndex;
  final int totalQuestions;
  final bool isCompleted;
  final bool isActive;
  final String? answersJson;
  final int? collectionId;
  final String? nodeId;

  const StudySession({
    this.id = 0,
    required this.bookId,
    required this.mode,
    required this.startTime,
    required this.lastActiveTime,
    this.currentIndex = 0,
    this.totalQuestions = 0,
    this.isCompleted = false,
    this.isActive = true,
    this.answersJson,
    this.collectionId,
    this.nodeId,
  });

  Map<String, dynamic> toMap() {
    return {
      if (id > 0) 'id': id,
      'bookId': bookId,
      'mode': mode,
      'startTime': startTime,
      'lastActiveTime': lastActiveTime,
      'currentIndex': currentIndex,
      'totalQuestions': totalQuestions,
      'isCompleted': isCompleted ? 1 : 0,
      'isActive': isActive ? 1 : 0,
      'answersJson': answersJson,
      'collectionId': collectionId,
      'nodeId': nodeId,
    };
  }

  factory StudySession.fromMap(Map<String, dynamic> map) {
    return StudySession(
      id: map['id'] as int? ?? 0,
      bookId: map['bookId'] as int? ?? 0,
      mode: map['mode'] as String? ?? 'Practice',
      startTime: map['startTime'] as int? ?? 0,
      lastActiveTime: map['lastActiveTime'] as int? ?? 0,
      currentIndex: map['currentIndex'] as int? ?? 0,
      totalQuestions: map['totalQuestions'] as int? ?? 0,
      isCompleted: (map['isCompleted'] as int? ?? 0) == 1,
      isActive: (map['isActive'] as int? ?? 1) == 1,
      answersJson: map['answersJson'] as String?,
      collectionId: map['collectionId'] as int?,
      nodeId: map['nodeId'] as String?,
    );
  }

  StudySession copyWith({
    int? id,
    int? bookId,
    String? mode,
    int? startTime,
    int? lastActiveTime,
    int? currentIndex,
    int? totalQuestions,
    bool? isCompleted,
    bool? isActive,
    String? answersJson,
    int? collectionId,
    String? nodeId,
  }) {
    return StudySession(
      id: id ?? this.id,
      bookId: bookId ?? this.bookId,
      mode: mode ?? this.mode,
      startTime: startTime ?? this.startTime,
      lastActiveTime: lastActiveTime ?? this.lastActiveTime,
      currentIndex: currentIndex ?? this.currentIndex,
      totalQuestions: totalQuestions ?? this.totalQuestions,
      isCompleted: isCompleted ?? this.isCompleted,
      isActive: isActive ?? this.isActive,
      answersJson: answersJson ?? this.answersJson,
      collectionId: collectionId ?? this.collectionId,
      nodeId: nodeId ?? this.nodeId,
    );
  }
}
