import '../data/models/chat_message.dart';
import '../data/models/question.dart';
import '../data/models/user_answer.dart';
import '../data/repositories/chat_repository.dart';
import '../domain/services/ai_provider_catalog.dart';
import '../domain/services/ai_service.dart';

/// Runs through the same event listener and chat UI as a provider stream.
class SimulatedTutor extends AiService {
  SimulatedTutor(super.settings);

  @override
  bool get isConfigured => true;

  @override
  bool get canSendToTutor => true;

  @override
  String get providerDisplayName => 'Offline';

  @override
  String get modelDisplayName => '模拟流 · Offline';

  @override
  bool get modelReasons => true;

  @override
  Stream<AiStreamEvent> streamChatEvents({
    required Question question,
    required List<ChatMessage> history,
    UserAnswer? answer,
  }) async* {
    await Future<void>.delayed(const Duration(milliseconds: 500));
    yield const AiResponseStarted();
    yield const AiReasoningProgress();
    await Future<void>.delayed(const Duration(milliseconds: 1400));

    final turn = history.where((message) => message.isUser).length;
    final sample =
        '''
**离线模拟** · 题目 #${question.id} · 第 $turn 轮

这是一段固定的示例回复，用于测试逐字显示。
你可以先收起面板，切到另一题，再回来查看进度。

### 示例：判断奇偶性

1. 看这个数能否被 **2** 整除。
2. 例如，四是**「偶数」**因为 \$4 = 2 \\times 2\$，余数为零。
3. 用代码表示就是 `4 % 2 == 0`。

> 本轮模拟已完成。''';
    for (final rune in sample.runes) {
      await Future<void>.delayed(const Duration(milliseconds: 75));
      yield AiTextDelta(String.fromCharCode(rune));
    }
  }
}

/// One practice page owns this store, isolated from SQLite and real chats.
class MemoryChatRepository implements ChatRepository {
  final List<ChatSession> sessions = [];
  final List<ChatMessage> messages = [];
  int _nextId = 1;

  @override
  Future<List<ChatSession>> getChatSessions(
    int questionId, {
    bool withMessagesOnly = false,
  }) async => [
    for (final session in sessions)
      if (session.questionId == questionId &&
          (!withMessagesOnly || messages.any((m) => m.sessionId == session.id)))
        session,
  ];

  @override
  Future<ChatSession> createSession(
    int questionId, [
    String title = 'New Chat',
  ]) async {
    final s = ChatSession(
      id: _nextId++,
      questionId: questionId,
      title: title,
      createdAt: 0,
    );
    sessions.insert(0, s);
    return s;
  }

  @override
  Future<void> deleteSession(int sessionId) async {
    sessions.removeWhere((s) => s.id == sessionId);
    messages.removeWhere((m) => m.sessionId == sessionId);
  }

  @override
  Future<void> updateScrollPosition(
    int sessionId,
    ChatScrollPosition position,
  ) async {
    final i = sessions.indexWhere((session) => session.id == sessionId);
    if (i < 0) return;
    sessions[i] = sessions[i].copyWith(
      lastScrollIndex: position.index,
      lastScrollOffset: position.offset,
      lastScrollAtBottom: position.isAtBottom,
    );
  }

  @override
  Future<List<ChatMessage>> getChatHistory(int sessionId) async =>
      messages.where((m) => m.sessionId == sessionId).toList();

  @override
  Future<ChatMessage> saveMessage(ChatMessage message) async {
    final saved = message.copyWith(id: _nextId++);
    messages.add(saved);
    return saved;
  }

  @override
  Future<List<ChatMessage>> saveReply(
    int sessionId,
    List<ChatMessage> replies, {
    required Set<int> replaceIds,
  }) async {
    messages.removeWhere(
      (m) => m.sessionId == sessionId && !m.isUser && replaceIds.contains(m.id),
    );
    return [for (final reply in replies) await saveMessage(reply)];
  }

  @override
  Future<void> clearBookChats(int bookId) async {
    sessions.clear();
    messages.clear();
  }
}
