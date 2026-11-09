import '../database/app_database.dart';
import '../models/chat_message.dart';

class ChatRepository {
  final AppDatabase _db;

  ChatRepository([AppDatabase? db]) : _db = db ?? AppDatabase.instance;

  Future<List<ChatSession>> getChatSessions(int questionId) async {
    final db = await _db.database;
    final rows = await db.query(
      'ai_chat_sessions',
      where: 'questionId = ?',
      whereArgs: [questionId],
      orderBy: 'createdAt DESC',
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

  Future<void> deleteMessage(int messageId) async {
    final db = await _db.database;
    await db.delete('ai_chat_history', where: 'id = ?', whereArgs: [messageId]);
  }

  Future<void> clearQuestionChats(int questionId) async {
    final sessions = await getChatSessions(questionId);
    for (final s in sessions) {
      await deleteSession(s.id);
    }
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
