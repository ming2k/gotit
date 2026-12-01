import '../database/app_database.dart';
import '../models/question.dart';
import '../models/question_type.dart';

class QuestionRepository {
  final AppDatabase _db;

  QuestionRepository(this._db);

  Future<List<Question>> getQuestions(int bookId) async {
    final db = await _db.database;
    final rows = await db.query(
      'questions',
      where: 'bookId = ?',
      whereArgs: [bookId],
      orderBy: 'sortOrder ASC, id ASC',
    );
    return await _populateQuestions(rows);
  }

  /// Questions belonging to [nodeId]. By default the entire subtree (the node
  /// plus all descendant chapters) is included, which is what "practice this
  /// chapter" means to a learner.
  Future<List<Question>> getQuestionsByNode(
    String nodeId, {
    bool includeDescendants = true,
  }) async {
    final db = await _db.database;
    if (!includeDescendants) {
      final rows = await db.query(
        'questions',
        where: 'nodeId = ?',
        whereArgs: [nodeId],
        orderBy: 'sortOrder ASC, id ASC',
      );
      return await _populateQuestions(rows);
    }

    final rows = await db.rawQuery(
      '''
      WITH RECURSIVE subtree(id) AS (
        SELECT id FROM nodes WHERE id = ?
        UNION ALL
        SELECT n.id FROM nodes n JOIN subtree s ON n.parentId = s.id
      )
      SELECT q.* FROM questions q
      JOIN nodes n ON q.nodeId = n.id
      WHERE n.id IN (SELECT id FROM subtree)
      ORDER BY n.sortOrder ASC, q.sortOrder ASC, q.id ASC
    ''',
      [nodeId],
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
      orderBy: 'sortOrder ASC, id ASC',
    );
    return await _populateQuestions(rows);
  }

  /// Questions whose id is returned by [idSubquery], in book order.
  ///
  /// A subquery instead of an `IN (?, ...)` list keeps large sets under
  /// SQLite's bound-variable limit.
  Future<List<Question>> getQuestionsSelectedBy(
    String idSubquery,
    List<Object?> arguments,
  ) async {
    final db = await _db.database;
    final rows = await db.rawQuery(
      'SELECT * FROM questions WHERE id IN ($idSubquery) '
      'ORDER BY sortOrder ASC, id ASC',
      arguments,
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

  /// All questions that can actually be answered (passage containers excluded).
  Future<List<Question>> getAnswerableQuestions(int bookId) async {
    final db = await _db.database;
    final rows = await db.rawQuery(
      'SELECT * FROM questions WHERE bookId = ? AND questionType != ? '
      'ORDER BY sortOrder ASC, id ASC',
      [bookId, QuestionType.passage.protocolValue],
    );
    return await _populateQuestions(rows);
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

  Future<List<Question>> _populateQuestions(
    List<Map<String, dynamic>> rows,
  ) async {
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
