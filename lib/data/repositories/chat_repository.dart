import '../database/app_database.dart';
import '../models/chat_message.dart';

class ChatRepository {
  final AppDatabase _db;

  ChatRepository(this._db);

  Future<List<ChatSession>> getChatSessions(
    int questionId, {
    bool withMessagesOnly = false,
  }) async {
    final db = await _db.database;
    final rows = await db.query(
      'ai_chat_sessions',
      where: withMessagesOnly
          ? 'questionId = ? AND EXISTS (SELECT 1 FROM ai_chat_history '
                'WHERE sessionId = ai_chat_sessions.id)'
          : 'questionId = ?',
      whereArgs: [questionId],
      orderBy: 'createdAt DESC, id DESC',
    );
    return rows.map((r) => ChatSession.fromMap(r)).toList();
  }

  Future<ChatSession> createSession(
    int questionId, [
    String title = 'New Chat',
  ]) async {
    final db = await _db.database;
    final now = DateTime.now().millisecondsSinceEpoch;
    final session = ChatSession(
      questionId: questionId,
      title: title,
      createdAt: now,
    );
    final id = await db.insert('ai_chat_sessions', session.toMap());
    return session.copyWith(id: id);
  }

  Future<void> deleteSession(int sessionId) async {
    final db = await _db.database;
    await db.transaction((txn) async {
      await txn.delete(
        'ai_chat_history',
        where: 'sessionId = ?',
        whereArgs: [sessionId],
      );
      await txn.delete(
        'ai_chat_sessions',
        where: 'id = ?',
        whereArgs: [sessionId],
      );
    });
  }

  Future<void> updateScrollPosition(
    int sessionId,
    ChatScrollPosition position,
  ) async {
    final db = await _db.database;
    await db.update(
      'ai_chat_sessions',
      {
        'lastScrollIndex': position.index,
        'lastScrollOffset': position.offset,
        'lastScrollAtBottom': position.isAtBottom ? 1 : 0,
      },
      where: 'id = ?',
      whereArgs: [sessionId],
    );
  }

  Future<List<ChatMessage>> getChatHistory(int sessionId) async {
    final db = await _db.database;
    final rows = await db.query(
      'ai_chat_history',
      where: 'sessionId = ?',
      whereArgs: [sessionId],
      orderBy: 'timestamp ASC, id ASC',
    );
    return rows.map((r) => ChatMessage.fromMap(r)).toList();
  }

  Future<ChatMessage> saveMessage(ChatMessage message) async {
    final db = await _db.database;
    final id = await db.insert('ai_chat_history', message.toMap());
    return message.copyWith(id: id);
  }

  /// Commit a reply and supersede its earlier attempt in one transaction.
  /// A failed write must never erase the last readable reply.
  Future<List<ChatMessage>> saveReply(
    int sessionId,
    List<ChatMessage> messages, {
    required Set<int> replaceIds,
  }) async {
    final db = await _db.database;
    return db.transaction((txn) async {
      for (final id in replaceIds) {
        await txn.delete(
          'ai_chat_history',
          where: 'sessionId = ? AND id = ? AND isUser = 0',
          whereArgs: [sessionId, id],
        );
      }
      final saved = <ChatMessage>[];
      for (final message in messages) {
        if (message.isUser || message.sessionId != sessionId) {
          throw ArgumentError('Reply must belong to the active session');
        }
        final id = await txn.insert('ai_chat_history', message.toMap());
        saved.add(message.copyWith(id: id));
      }
      return saved;
    });
  }

  Future<void> clearBookChats(int bookId) async {
    final db = await _db.database;
    await db.rawDelete(
      '''
      DELETE FROM ai_chat_history WHERE sessionId IN (
        SELECT id FROM ai_chat_sessions WHERE questionId IN (
          SELECT id FROM questions WHERE bookId = ?
        )
      )
    ''',
      [bookId],
    );
    await db.rawDelete(
      '''
      DELETE FROM ai_chat_sessions WHERE questionId IN (
        SELECT id FROM questions WHERE bookId = ?
      )
    ''',
      [bookId],
    );
  }
}
