import 'practice_scope.dart';

/// A resumable practice position or a simulated test attempt.
///
/// Practice sessions exist only for resumable scopes (whole book or one
/// chapter, see [PracticeScope]); at most one is active per book, mode, and
/// [nodeId]. Test sessions carry ordered responses in [answersJson].
class StudySession {
  final int id;

  /// Null only for submitted tests whose source book was deleted.
  final int? bookId;
  final String mode;
  final int startTime;
  final int lastActiveTime;
  final int currentIndex;
  final int totalQuestions;
  final bool isCompleted;
  final bool isActive;
  final String? testBookName;
  final String? testPackageHash;
  final String? answersJson;
  final int elapsedSeconds;

  /// Chapter the session covers, or `null` for the whole book.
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
    this.testBookName,
    this.testPackageHash,
    this.answersJson,
    this.elapsedSeconds = 0,
    this.nodeId,
  });

  PracticeScope get scope => PracticeScope.forNode(nodeId);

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
      'testBookName': testBookName,
      'testPackageHash': testPackageHash,
      'answersJson': answersJson,
      'elapsedSeconds': elapsedSeconds,
      'nodeId': nodeId,
    };
  }

  factory StudySession.fromMap(Map<String, dynamic> map) {
    return StudySession(
      id: map['id'] as int? ?? 0,
      bookId: map['bookId'] as int?,
      mode: map['mode'] as String? ?? 'Practice',
      startTime: map['startTime'] as int? ?? 0,
      lastActiveTime: map['lastActiveTime'] as int? ?? 0,
      currentIndex: map['currentIndex'] as int? ?? 0,
      totalQuestions: map['totalQuestions'] as int? ?? 0,
      isCompleted: (map['isCompleted'] as int? ?? 0) == 1,
      isActive: (map['isActive'] as int? ?? 1) == 1,
      testBookName: map['testBookName'] as String?,
      testPackageHash: map['testPackageHash'] as String?,
      answersJson: map['answersJson'] as String?,
      elapsedSeconds: map['elapsedSeconds'] as int? ?? 0,
      nodeId: map['nodeId'] as String?,
    );
  }
}
