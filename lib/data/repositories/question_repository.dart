import '../database/app_database.dart';
import '../models/question.dart';

class QuestionRepository {
  final AppDatabase _db;

  QuestionRepository([AppDatabase? db]) : _db = db ?? AppDatabase.instance;

  Future<List<Question>> getQuestions(int bookId) async {
    final db = await _db.database;
    final rows = await db.query(
      'questions',
      where: 'bookId = ?',
      whereArgs: [bookId],
      orderBy: 'id ASC',
    );
    return await _populateQuestions(rows);
  }

  Future<List<Question>> getQuestionsByNode(String nodeId) async {
    final db = await _db.database;
    final rows = await db.query(
      'questions',
      where: 'nodeId = ?',
      whereArgs: [nodeId],
      orderBy: 'id ASC',
    );
    return await _populateQuestions(rows);
  }

  Future<List<Question>> getQuestionsByIds(List<int> ids) async {
    if (ids.isEmpty) return [];
    final db = await _db.database;
    final placeholders = List.filled(ids.length, '?').join(',');
    final rows = await db.query(
      'questions',
      where: 'id IN ($placeholders)',
      whereArgs: ids,
      orderBy: 'id ASC',
    );
    return await _populateQuestions(rows);
  }

  Future<Question?> getQuestionById(int id) async {
    final db = await _db.database;
    final rows = await db.query(
      'questions',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final list = await _populateQuestions(rows);
    return list.isNotEmpty ? list.first : null;
  }

  Future<List<int>> getAnswerableQuestionIds(int bookId) async {
    final db = await _db.database;
    final rows = await db.rawQuery(
      "SELECT id FROM questions WHERE bookId = ? AND questionType != 'passage' ORDER BY id ASC",
      [bookId],
    );
    return rows.map((r) => r['id'] as int).toList();
  }

  Future<int> insertQuestion(Question question) async {
    final db = await _db.database;
    return await db.insert('questions', question.toMap());
  }

  Future<void> insertQuestions(List<Question> questions) async {
    final db = await _db.database;
    final batch = db.batch();
    for (final q in questions) {
      batch.insert('questions', q.toMap());
    }
    await batch.commit(noResult: true);
  }

  Future<List<Question>> _populateQuestions(List<Map<String, dynamic>> rows) async {
    final List<int> parentIds = [];
    for (final r in rows) {
      final pid = r['parentId'] as int?;
      if (pid != null && pid > 0) {
        parentIds.add(pid);
      }
    }

    final Map<int, String> parentContentMap = {};
    if (parentIds.isNotEmpty) {
      final db = await _db.database;
      final distinctParentIds = parentIds.toSet().toList();
      final placeholders = List.filled(distinctParentIds.length, '?').join(',');
      final pRows = await db.query(
        'questions',
        columns: ['id', 'content'],
        where: 'id IN ($placeholders)',
        whereArgs: distinctParentIds,
      );
      for (final pr in pRows) {
        parentContentMap[pr['id'] as int] = pr['content'] as String? ?? '';
      }
    }

    return rows.map((r) {
      final pid = r['parentId'] as int?;
      final parentContent = pid != null ? parentContentMap[pid] : null;
      return Question.fromMap(r, parentContent: parentContent);
    }).toList();
  }
}
