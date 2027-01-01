import 'dart:math' as math;

import 'package:ezp/ezp.dart';

import '../database/app_database.dart';
import '../database/sqlite_ids.dart';
import '../models/question.dart';
import '../models/question_search.dart';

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
    final rows = <Map<String, dynamic>>[];
    for (final (placeholders, batch) in sqliteIdBatches(ids)) {
      rows.addAll(
        await db.query(
          'questions',
          where: 'id IN ($placeholders)',
          whereArgs: batch,
        ),
      );
    }
    final questions = await _populateQuestions(rows);
    questions.sort((a, b) {
      final order = a.sortOrder.compareTo(b.sortOrder);
      return order != 0 ? order : a.id.compareTo(b.id);
    });
    return questions;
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

  /// Sample IDs before fetching question bodies. Even very large banks only
  /// send the selected paper and its parent passages across the SQLite boundary.
  Future<List<Question>> drawTestPaper(
    int bookId, {
    String? nodeId,
    required int count,
  }) async {
    if (count <= 0) throw ArgumentError.value(count, 'count');
    final db = await _db.database;
    const subtree = '''
      WITH RECURSIVE tree(id) AS (
        SELECT id FROM nodes WHERE id = ? AND bookId = ?
        UNION ALL
        SELECT n.id FROM nodes n JOIN tree t ON n.parentId = t.id
        WHERE n.bookId = ?
      )
    ''';
    final rows = await db.rawQuery(
      '''
      ${nodeId == null ? '' : subtree}
      SELECT id FROM questions
      WHERE bookId = ? AND questionType NOT IN (?, ?)
        ${nodeId == null ? '' : 'AND nodeId IN (SELECT id FROM tree)'}
      ORDER BY random() LIMIT ?
      ''',
      [
        if (nodeId != null) ...[nodeId, bookId, bookId],
        bookId,
        QuestionType.passage.protocolValue,
        QuestionType.flashcard.protocolValue,
        count,
      ],
    );
    final ids = rows.map((row) => row['id'] as int).toList();
    final byId = {for (final q in await getQuestionsByIds(ids)) q.id: q};
    return [for (final id in ids) byId[id]!];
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

  /// Searches answerable questions in [bookId] across the selected [fields],
  /// in document order.
  ///
  /// Every whitespace-separated term in [query] must match at least one
  /// enabled field. Choice matching is verified against decoded choice content
  /// so JSON structure keys (e.g. `"key"`, `"content"`) never produce false
  /// positives.
  Future<QuestionSearchResult> searchInBook(
    int bookId,
    String query, {
    Set<QuestionSearchField> fields = QuestionSearchField.defaults,
    int limit = 100,
  }) async {
    final terms = tokenizeSearchQuery(query);
    if (terms.isEmpty || fields.isEmpty || limit <= 0) {
      return QuestionSearchResult.empty;
    }

    final includeStem = fields.contains(QuestionSearchField.stem);
    final includeChoices = fields.contains(QuestionSearchField.choices);
    final includeExplanation = fields.contains(QuestionSearchField.explanation);

    final termClauses = <String>[];
    final termArgs = <Object?>[];
    for (final term in terms) {
      final escaped = term
          .replaceAll(r'\', r'\\')
          .replaceAll('%', r'\%')
          .replaceAll('_', r'\_');
      final pattern = '%$escaped%';
      final predicates = <String>[];
      if (includeStem) {
        predicates.add("q.content LIKE ? ESCAPE '\\'");
        predicates.add("q.front LIKE ? ESCAPE '\\'");
        predicates.add("p.content LIKE ? ESCAPE '\\'");
        termArgs.addAll([pattern, pattern, pattern]);
      }
      if (includeChoices) {
        predicates.add("q.choices LIKE ? ESCAPE '\\'");
        termArgs.add(pattern);
      }
      if (includeExplanation) {
        predicates.add("q.explanation LIKE ? ESCAPE '\\'");
        predicates.add("q.back LIKE ? ESCAPE '\\'");
        predicates.add("(q.questionType = ? AND q.answer LIKE ? ESCAPE '\\')");
        termArgs.addAll([
          pattern,
          pattern,
          QuestionType.flashcard.protocolValue,
          pattern,
        ]);
      }
      termClauses.add('(${predicates.join(' OR ')})');
    }

    final db = await _db.database;
    final batchSize = math.max(limit * 2, 200);
    final hits = <QuestionSearchHit>[];
    var offset = 0;
    var hasMore = false;

    while (true) {
      final rows = await db.rawQuery(
        '''
        WITH RECURSIVE tree(id, path) AS (
          SELECT id, printf('%020d', sortOrder)
          FROM nodes
          WHERE bookId = ? AND parentId IS NULL
          UNION ALL
          SELECT c.id, t.path || '/' || printf('%020d', c.sortOrder)
          FROM nodes c JOIN tree t ON c.parentId = t.id
        )
        SELECT q.* FROM questions q
        LEFT JOIN tree n ON n.id = q.nodeId
        LEFT JOIN questions p ON p.id = q.parentId
        WHERE q.bookId = ? AND q.questionType != ?
          AND ${termClauses.join(' AND ')}
        ORDER BY n.path, n.id, COALESCE(p.sortOrder, q.sortOrder),
                 COALESCE(p.id, q.id), q.parentId IS NOT NULL, q.sortOrder, q.id
        LIMIT ? OFFSET ?
        ''',
        [
          bookId,
          bookId,
          QuestionType.passage.protocolValue,
          ...termArgs,
          batchSize,
          offset,
        ],
      );
      if (rows.isEmpty) break;
      final candidates = await _populateQuestions(rows);
      for (final question in candidates) {
        final matched = matchQuestionFields(question, terms, fields);
        if (matched == null) continue;
        if (hits.length >= limit) {
          hasMore = true;
          break;
        }
        hits.add(QuestionSearchHit(question: question, matchedFields: matched));
      }
      if (hasMore || rows.length < batchSize) break;
      offset += rows.length;
    }

    return QuestionSearchResult(hits: hits, hasMore: hasMore);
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
    final parentIds = <int>{};
    for (final r in rows) {
      final pid = r['parentId'] as int?;
      if (pid != null && pid > 0) {
        parentIds.add(pid);
      }
    }

    final Map<int, String> parentContentMap = {};
    for (final (placeholders, batch) in sqliteIdBatches(parentIds)) {
      final db = await _db.database;
      final pRows = await db.query(
        'questions',
        columns: ['id', 'content'],
        where: 'id IN ($placeholders)',
        whereArgs: batch,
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
