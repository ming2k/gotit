import 'package:sqflite/sqflite.dart';

import '../database/app_database.dart';
import '../database/round_storage.dart';
import '../database/sqlite_ids.dart';
import '../models/practice_scope.dart';
import '../models/question.dart';
import 'question_repository.dart';

/// Sizes of the review sets of one book.
class ReviewCounts {
  final int mistakes;
  final int starred;
  final int everWrong;

  const ReviewCounts({this.mistakes = 0, this.starred = 0, this.everWrong = 0});

  static const ReviewCounts empty = ReviewCounts();

  int of(ReviewSet set) => switch (set) {
    ReviewSet.mistakes => mistakes,
    ReviewSet.starred => starred,
  };

  bool get isEmpty => mistakes == 0 && starred == 0;
}

/// The single owner of review-set membership (ADR-0018).
///
/// - `mistakes`: the latest graded answer is wrong across all practice rounds
/// - `starred`: a row in `starred_questions`
class ReviewRepository {
  final AppDatabase _db;
  final QuestionRepository _questionRepository;

  ReviewRepository(this._db, [QuestionRepository? questionRepository])
    : _questionRepository = questionRepository ?? QuestionRepository(_db);

  // Row ids reflect commit order even if the device clock moves backwards.
  static const _wrong =
      '''
    a.isCorrect = 0 AND a.id = (
      SELECT MAX(l.id) FROM ${RoundStorage.effectiveAttempts} l
      WHERE l.questionId = a.questionId AND l.isCorrect IS NOT NULL
    )
  ''';

  static String questionIdsSql(ReviewSet set) => switch (set) {
    ReviewSet.mistakes =>
      'SELECT a.questionId FROM ${RoundStorage.effectiveAttempts} a WHERE a.bookId = ? AND $_wrong',
    ReviewSet.starred =>
      'SELECT questionId FROM starred_questions WHERE bookId = ?',
  };

  /// Counts for [bookIds], or for every book when [bookIds] is `null`.
  /// Books with no review items are included with zero counts.
  Future<Map<int, ReviewCounts>> getCounts({List<int>? bookIds}) async {
    if (bookIds != null && bookIds.isEmpty) return {};
    final db = await _db.database;
    final batches = bookIds == null
        ? const [('', <int>[])]
        : sqliteIdBatches(bookIds);
    final result = <int, ReviewCounts>{};
    for (final (placeholders, ids) in batches) {
      final filter = bookIds == null ? '' : 'WHERE b.id IN ($placeholders)';
      final rows = await db.rawQuery('''
      SELECT b.id AS bookId,
        (SELECT COUNT(*) FROM ${RoundStorage.effectiveAttempts} a
          WHERE a.bookId = b.id AND $_wrong) AS mistakes,
        (SELECT COUNT(DISTINCT a.questionId) FROM ${RoundStorage.effectiveAttempts} a
          WHERE a.bookId = b.id AND a.isCorrect = 0) AS everWrong,
        (SELECT COUNT(*) FROM starred_questions q
          WHERE q.bookId = b.id) AS starred
      FROM books b
      $filter
      ''', ids);
      for (final row in rows) {
        result[row['bookId'] as int] = ReviewCounts(
          mistakes: (row['mistakes'] as num?)?.toInt() ?? 0,
          starred: (row['starred'] as num?)?.toInt() ?? 0,
          everWrong: row['everWrong'] as int,
        );
      }
    }
    return result;
  }

  /// The questions currently in [set] for [bookId], in book order.
  Future<List<Question>> getQuestions(int bookId, ReviewSet set) =>
      _questionRepository.getQuestionsSelectedBy(questionIdsSql(set), [bookId]);

  Future<List<Question>> getEverWrongQuestions(
    int bookId,
  ) => _questionRepository.getQuestionsSelectedBy(
    'SELECT DISTINCT questionId FROM ${RoundStorage.effectiveAttempts} WHERE bookId = ? AND isCorrect = 0',
    [bookId],
  );

  Future<Set<int>> getStarredIds(int bookId) async {
    final db = await _db.database;
    final rows = await db.query(
      'starred_questions',
      columns: ['questionId'],
      where: 'bookId = ?',
      whereArgs: [bookId],
    );
    return {for (final row in rows) row['questionId'] as int};
  }

  Future<void> setStarred(int bookId, int questionId, bool starred) async {
    final db = await _db.database;
    if (starred) {
      await db.insert('starred_questions', {
        'questionId': questionId,
        'bookId': bookId,
        'starredAt': DateTime.now().millisecondsSinceEpoch,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
    } else {
      await db.delete(
        'starred_questions',
        where: 'questionId = ?',
        whereArgs: [questionId],
      );
    }
  }
}
