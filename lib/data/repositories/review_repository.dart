import 'package:sqflite/sqflite.dart';

import '../database/app_database.dart';
import '../database/sqlite_ids.dart';
import '../models/practice_scope.dart';
import '../models/question.dart';
import 'question_repository.dart';

/// Sizes of the review sets of one book.
class ReviewCounts {
  final int mistakes;
  final int starred;

  const ReviewCounts({this.mistakes = 0, this.starred = 0});

  static const ReviewCounts empty = ReviewCounts();

  int of(ReviewSet set) => switch (set) {
    ReviewSet.mistakes => mistakes,
    ReviewSet.starred => starred,
  };

  bool get isEmpty => mistakes == 0 && starred == 0;
}

/// The single owner of review-set membership (ADR-0018).
///
/// - `mistakes`: the latest graded answer is wrong (`user_answers.isCorrect = 0`)
/// - `starred`: a row in `starred_questions`
class ReviewRepository {
  final AppDatabase _db;
  final QuestionRepository _questionRepository;

  ReviewRepository(this._db, [QuestionRepository? questionRepository])
    : _questionRepository = questionRepository ?? QuestionRepository(_db);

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
        (SELECT COUNT(*) FROM user_answers a
          WHERE a.bookId = b.id AND a.isCorrect = 0) AS mistakes,
        (SELECT COUNT(*) FROM starred_questions q
          WHERE q.bookId = b.id) AS starred
      FROM books b
      $filter
      ''', ids);
      for (final row in rows) {
        result[row['bookId'] as int] = ReviewCounts(
          mistakes: (row['mistakes'] as num?)?.toInt() ?? 0,
          starred: (row['starred'] as num?)?.toInt() ?? 0,
        );
      }
    }
    return result;
  }

  /// The questions currently in [set] for [bookId], in book order.
  Future<List<Question>> getQuestions(int bookId, ReviewSet set) async {
    return switch (set) {
      ReviewSet.mistakes => _questionRepository.getQuestionsSelectedBy(
        'SELECT questionId FROM user_answers WHERE bookId = ? AND isCorrect = 0',
        [bookId],
      ),
      ReviewSet.starred => _questionRepository.getQuestionsSelectedBy(
        'SELECT questionId FROM starred_questions WHERE bookId = ?',
        [bookId],
      ),
    };
  }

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
