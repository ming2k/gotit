import 'package:ezp/ezp.dart';

import '../database/app_database.dart';
import '../models/question.dart';

class QuestionRepository {
  final AppDatabase _db;

  QuestionRepository(this._db);

  Future<List<Question>> getQuestions(int bookId) => _inDocumentOrder(
    roots: 'bookId = ? AND parentId IS NULL',
    rootArgument: bookId,
    filter: 'q.bookId = ?',
    filterArguments: [bookId],
  );

  /// By default, practice the whole chapter including its descendants.
  Future<List<Question>> getQuestionsByNode(
    String nodeId, {
    bool includeDescendants = true,
  }) => _inDocumentOrder(
    roots: 'id = ?',
    rootArgument: nodeId,
    filter: includeDescendants ? 'n.id IS NOT NULL' : 'q.nodeId = ?',
    filterArguments: includeDescendants ? const [] : [nodeId],
  );

  // Node positions are local to siblings. Pad each path component so chapter
  // 2 precedes chapter 10. Passage children share their parent's position.
  Future<List<Question>> _inDocumentOrder({
    required String roots,
    required Object rootArgument,
    required String filter,
    required List<Object?> filterArguments,
  }) async {
    final db = await _db.database;
    final rows = await db.rawQuery(
      '''
      WITH RECURSIVE tree(id, path) AS (
        SELECT id, printf('%020d', sortOrder) FROM nodes WHERE $roots
        UNION ALL
        SELECT c.id, t.path || '/' || printf('%020d', c.sortOrder)
        FROM nodes c JOIN tree t ON c.parentId = t.id
      )
      SELECT q.* FROM questions q
      LEFT JOIN tree n ON n.id = q.nodeId
      LEFT JOIN questions p ON p.id = q.parentId
      WHERE $filter
      ORDER BY n.path, n.id, COALESCE(p.sortOrder, q.sortOrder),
               COALESCE(p.id, q.id), q.parentId IS NOT NULL, q.sortOrder, q.id
      ''',
      [rootArgument, ...filterArguments],
    );
    return _populateQuestions(rows);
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
