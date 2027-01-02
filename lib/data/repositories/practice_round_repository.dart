import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../database/app_database.dart';
import '../database/round_storage.dart';
import '../database/sqlite_ids.dart';
import '../models/practice_progress.dart';
import '../models/practice_round.dart';
import '../models/practice_scope.dart';
import '../models/user_answer.dart';
import 'review_repository.dart';
import 'user_answer_repository.dart';

/// Persists practice rounds, ordered items, drafts and immutable attempts.
///
/// Whole-bank, chapter, selected and explicitly repeated papers keep fixed
/// membership. Active live review rounds (`mistakes` and `starred` without a
/// `parentRoundId`) retain drafts, answered and reset items while syncing untouched
/// items with current review membership (ADR-0028, ADR-0029).
final class PracticeRoundRepository {
  PracticeRoundRepository(this._db);

  final AppDatabase _db;

  static int get _now => DateTime.now().millisecondsSinceEpoch;

  static String _type(PracticeScope scope) => switch (scope) {
    BookScope() => 'book',
    ChapterScope() => 'chapter',
    ReviewScope(:final set) => set.name,
    QuestionIdsScope() => 'selected',
  };

  static PracticeScope _scope(Map<String, Object?> row) =>
      switch (row['scopeType']) {
        'book' => const BookScope(),
        'chapter' => ChapterScope(row['nodeId'] as String),
        'mistakes' => const ReviewScope(ReviewSet.mistakes),
        'starred' => const ReviewScope(ReviewSet.starred),
        'selected' => const QuestionIdsScope([]),
        _ => throw StateError('Unknown practice scope'),
      };

  static PracticeRound _summary(Map<String, Object?> row) {
    return PracticeRound(
      id: row['id'] as int,
      bookId: row['bookId'] as int,
      number: row['displayNumber'] as int,
      isLegacy: row['number'] == 0,
      scope: _scope(row),
      chapterTitle: row['chapterTitle'] as String?,
      selectedOrigin: row['selectedOrigin'] == null
          ? null
          : SelectedOrigin.values.byName(row['selectedOrigin'] as String),
      parentRoundId: row['parentRoundId'] as int?,
      isActive: row['status'] == 'active',
      isCompleted: row['status'] == 'completed',
      startedAt: row['startedAt'] as int,
      lastActiveAt: row['lastActiveAt'] as int,
      endedAt: row['endedAt'] as int?,
      currentIndex: row['currentIndex'] as int,
      totalQuestions: row['totalQuestions'] as int,
      progress: PracticeProgress(
        studiedCount: row['studied'] as int,
        gradedCount: row['graded'] as int,
        correctCount: row['correct'] as int,
        lastAnsweredAt: row['lastAnsweredAt'] as int? ?? 0,
      ),
    );
  }

  static Future<List<PracticeRound>> _summaries(
    DatabaseExecutor db,
    String where,
    List<Object?> args,
  ) async {
    // Schema v5 reserves stored number 0 for a carried-over bookmark.
    // Shift that scope only, including later rounds already saved as 1, 2…
    // Check all rounds even when the caller requests only an active paper.
    final rows = await db.rawQuery('''
      SELECT r.*, n.title AS chapterTitle, COUNT(a.id) AS studied,
             r.number + EXISTS (
               SELECT 1 FROM practice_rounds baseline
               WHERE baseline.bookId = r.bookId AND baseline.scopeType = r.scopeType
                 AND IFNULL(baseline.nodeId, '') = IFNULL(r.nodeId, '')
                 AND IFNULL(baseline.selectedOrigin, '') = IFNULL(r.selectedOrigin, '')
                 AND baseline.number = 0
             ) AS displayNumber,
             COUNT(a.isCorrect) AS graded, MAX(a.answeredAt) AS lastAnsweredAt,
             SUM(CASE WHEN a.isCorrect = 1 THEN 1 ELSE 0 END) AS correct
      FROM practice_rounds r LEFT JOIN nodes n ON n.id = r.nodeId
      LEFT JOIN practice_round_items i ON i.roundId = r.id
      LEFT JOIN answer_attempts a ON a.id = i.attemptId
      WHERE $where GROUP BY r.id ORDER BY r.lastActiveAt DESC, r.id DESC
    ''', args);
    return rows.map(_summary).toList();
  }

  /// Reconciles active live review rounds (`mistakes` and `starred` without a
  /// `parentRoundId`) against current review membership.
  ///
  /// Items with a draft or any attempt in the round stay anchored so completed
  /// work and reset items are never discarded. Untouched items that leave the
  /// live set are pruned, untouched surviving items refresh their comparison
  /// pointer, and newly qualifying questions are appended in book order. Never
  /// updates `lastActiveAt` so background work in another scope cannot hijack
  /// resume ordering. Empty untouched rounds are deleted.
  static Future<void> _syncActiveReviewRounds(
    DatabaseExecutor db, {
    int? bookId,
  }) async {
    final where = <String>[
      "status = 'active'",
      "scopeType IN ('mistakes', 'starred')",
      'parentRoundId IS NULL',
      if (bookId != null) 'bookId = ?',
    ];
    final rounds = await db.query(
      'practice_rounds',
      columns: ['id', 'bookId', 'scopeType', 'currentIndex', 'totalQuestions'],
      where: where.join(' AND '),
      whereArgs: [?bookId],
    );
    if (rounds.isEmpty) return;
    final now = _now;
    for (final row in rounds) {
      await _syncReviewRound(db, row, now);
    }
  }

  static Future<void> _syncReviewRound(
    DatabaseExecutor db,
    Map<String, Object?> round,
    int now,
  ) async {
    final roundId = round['id'] as int;
    final bookId = round['bookId'] as int;
    final set = ReviewSet.values.byName(round['scopeType'] as String);
    final oldIndex = round['currentIndex'] as int;
    final oldTotal = round['totalQuestions'] as int;
    final existing = await db.rawQuery(
      '''
      SELECT i.questionId, i.position, i.previousAttemptId,
             i.draft IS NOT NULL OR i.attemptId IS NOT NULL OR EXISTS (
               SELECT 1 FROM answer_attempts a
               WHERE a.roundId = i.roundId AND a.questionId = i.questionId
             ) AS anchored,
             (
               SELECT MAX(a.id) FROM ${RoundStorage.effectiveAttempts} a
               WHERE a.questionId = i.questionId
             ) AS latestAttemptId
      FROM practice_round_items i
      WHERE i.roundId = ?
      ORDER BY i.position
      ''',
      [roundId],
    );
    final liveIds = await _questionIds(db, bookId, ReviewScope(set), null);
    final liveSet = liveIds.toSet();

    final kept = <Map<String, Object?>>[];
    final keptIds = <int>{};
    final removedIds = <int>[];
    var hasStalePrevious = false;
    for (final row in existing) {
      final id = row['questionId'] as int;
      final anchored = row['anchored'] != 0;
      if (anchored || liveSet.contains(id)) {
        kept.add(row);
        keptIds.add(id);
        if (!anchored && row['previousAttemptId'] != row['latestAttemptId']) {
          hasStalePrevious = true;
        }
      } else {
        removedIds.add(id);
      }
    }
    final addedIds = [
      for (final id in liveIds)
        if (!keptIds.contains(id)) id,
    ];
    if (removedIds.isEmpty && addedIds.isEmpty && !hasStalePrevious) {
      return;
    }

    final nextTotal = kept.length + addedIds.length;
    if (nextTotal == 0) {
      await db.delete('practice_rounds', where: 'id = ?', whereArgs: [roundId]);
      return;
    }

    for (final (placeholders, batch) in sqliteIdBatches(
      removedIds,
      reserved: 1,
    )) {
      await db.rawDelete(
        'DELETE FROM practice_round_items '
        'WHERE roundId = ? AND questionId IN ($placeholders)',
        [roundId, ...batch],
      );
    }

    // Surviving items only shift toward zero (`newPos <= oldPos`), so updating
    // in ascending `newPos` order after deleting removed rows never collides
    // with `UNIQUE (roundId, position)`.
    var updates = db.batch();
    for (var newPos = 0; newPos < kept.length; newPos++) {
      final row = kept[newPos];
      final oldPos = row['position'] as int;
      final anchored = row['anchored'] != 0;
      final latest = row['latestAttemptId'] as int?;
      final prevChanged = !anchored && row['previousAttemptId'] != latest;
      if (oldPos == newPos && !prevChanged) continue;
      updates.update(
        'practice_round_items',
        {
          if (oldPos != newPos) 'position': newPos,
          if (prevChanged) 'previousAttemptId': latest,
        },
        where: 'roundId = ? AND questionId = ?',
        whereArgs: [roundId, row['questionId'] as int],
      );
      if (updates.length == 400) {
        await updates.commit(noResult: true);
        updates = db.batch();
      }
    }
    if (updates.length > 0) await updates.commit(noResult: true);

    await RoundStorage.freezeItems(
      db,
      roundId,
      addedIds,
      startPosition: kept.length,
    );

    var keptBefore = 0;
    for (var i = 0; i < oldIndex && i < existing.length; i++) {
      if (keptIds.contains(existing[i]['questionId'] as int)) keptBefore++;
    }
    final nextIndex = keptBefore.clamp(0, nextTotal - 1);
    if (nextTotal != oldTotal || nextIndex != oldIndex) {
      await db.update(
        'practice_rounds',
        {'totalQuestions': nextTotal, 'currentIndex': nextIndex},
        where: 'id = ?',
        whereArgs: [roundId],
      );
    }
    await RoundStorage.completeIfFinished(db, roundId, now);
  }

  Future<List<PracticeRound>> list({int? bookId, bool? active}) async {
    final db = await _db.database;
    return db.transaction((txn) async {
      await _syncActiveReviewRounds(txn, bookId: bookId);
      final where = [
        if (bookId != null) 'r.bookId = ?',
        if (active != null)
          active ? "r.status = 'active'" : "r.status <> 'active'",
      ];
      return _summaries(txn, where.isEmpty ? '1' : where.join(' AND '), [
        ?bookId,
      ]);
    });
  }

  Future<PracticeRound?> mostRecentActive() async {
    final db = await _db.database;
    return db.transaction((txn) async {
      await _syncActiveReviewRounds(txn);
      return (await _summaries(txn, '''
        r.id = (SELECT id FROM practice_rounds WHERE status = 'active'
                ORDER BY lastActiveAt DESC, id DESC LIMIT 1)
      ''', [])).firstOrNull;
    });
  }

  Future<Map<(int, PracticeScope), int>> lastNumbers() async {
    final db = await _db.database;
    return db.transaction((txn) async {
      await _syncActiveReviewRounds(txn);
      final rows = await txn.rawQuery('''
        SELECT bookId, scopeType, MAX(number) + (MIN(number) = 0) AS number
        FROM practice_rounds
        WHERE scopeType IN ('book', 'mistakes', 'starred') GROUP BY bookId, scopeType
      ''');
      return {
        for (final row in rows)
          (row['bookId'] as int, _scope(row)): row['number'] as int,
      };
    });
  }

  /// Compare only finished papers with exactly the same question set.
  /// The item primary key excludes duplicates, so equal size and a single
  /// subset check prove identity without transferring candidate papers.
  Future<RoundPaper?> comparisonBase(PracticeRound round) async {
    if (!round.isCompleted || round.progress.accuracy == null) {
      return null;
    }
    final db = await _db.database;
    return db.transaction((txn) async {
      final id = Sqflite.firstIntValue(
        await txn.rawQuery(
          '''
        SELECT r.id
        FROM practice_rounds r JOIN practice_rounds current ON current.id = ?
        WHERE r.bookId = current.bookId AND r.scopeType = current.scopeType
          AND r.nodeId IS current.nodeId AND r.id < current.id
          AND r.selectedOrigin IS current.selectedOrigin
          AND current.status = 'completed' AND r.status = 'completed'
          AND r.totalQuestions = current.totalQuestions
          AND NOT EXISTS (
            SELECT 1 FROM practice_round_items old
            WHERE old.roundId = r.id AND NOT EXISTS (
              SELECT 1 FROM practice_round_items item
              WHERE item.roundId = current.id AND item.questionId = old.questionId
            )
          )
        ORDER BY (r.id = current.parentRoundId) DESC, r.id DESC LIMIT 1
      ''',
          [round.id],
        ),
      );
      return id == null ? null : _read(txn, id);
    });
  }

  static Future<List<int>> _questionIds(
    DatabaseExecutor db,
    int bookId,
    PracticeScope scope,
    List<int>? override,
  ) async {
    final selection =
        override ?? (scope is QuestionIdsScope ? scope.questionIds : null);
    if (selection != null) {
      final ids = selection.toSet();
      for (final (placeholders, batch) in sqliteIdBatches(ids, reserved: 1)) {
        final rows = await db.rawQuery(
          '''
          SELECT COUNT(*) FROM questions WHERE bookId = ? AND questionType <> 'passage'
            AND id IN ($placeholders)
        ''',
          [bookId, ...batch],
        );
        if (Sqflite.firstIntValue(rows) != batch.length) {
          throw ArgumentError('Selected questions do not belong to the bank');
        }
      }
      return ids.toList();
    }
    if (scope is ReviewScope) {
      final rows = await db.rawQuery(
        '''
        SELECT id FROM questions WHERE bookId = ? AND questionType <> 'passage'
          AND id IN (${ReviewRepository.questionIdsSql(scope.set)})
        ORDER BY sortOrder, id
      ''',
        [bookId, bookId],
      );
      return [for (final row in rows) row['id'] as int];
    }
    return RoundStorage.orderedIds(db, bookId, nodeId: scope.nodeId);
  }

  /// Scope selection, live review reconciliation, active-round replacement,
  /// item order and comparison pointers belong to one transaction. An empty
  /// selection leaves fixed active rounds untouched and returns `null`.
  Future<RoundPaper?> open(
    int bookId,
    PracticeScope scope, {
    int? roundId,
    bool fresh = false,
    int? parentRoundId,
    SelectedOrigin? selectedOrigin,
    List<int>? questionIds,
  }) async {
    if (scope is ReviewScope && questionIds != null && parentRoundId == null) {
      throw ArgumentError('Repeating a review paper requires parentRoundId');
    }
    final db = await _db.database;
    return db.transaction((txn) async {
      await _syncActiveReviewRounds(txn, bookId: bookId);
      final type = _type(scope);
      final scopeArgs = [bookId, type, scope.nodeId ?? ''];
      const sameScope =
          "bookId = ? AND scopeType = ? AND IFNULL(nodeId, '') = ?";
      int? resume = roundId;
      if (resume == null && !fresh && scope is! QuestionIdsScope) {
        resume = Sqflite.firstIntValue(
          await txn.rawQuery(
            "SELECT id FROM practice_rounds WHERE $sameScope AND status = 'active'",
            scopeArgs,
          ),
        );
      }
      final now = _now;
      if (resume != null) {
        final existing = await txn.query(
          'practice_rounds',
          columns: ['bookId'],
          where: 'id = ?',
          whereArgs: [resume],
        );
        if (existing.isEmpty) {
          if (scope is ReviewScope) return null;
          throw StateError('Unknown practice round');
        }
        if (existing.single['bookId'] != bookId) {
          throw StateError('Mismatched practice round');
        }
        await txn.update(
          'practice_rounds',
          {'lastActiveAt': now},
          where: "id = ? AND bookId = ? AND status = 'active'",
          whereArgs: [resume, bookId],
        );
        return _read(txn, resume);
      }

      final ids = await _questionIds(txn, bookId, scope, questionIds);
      if (ids.isEmpty) return null;
      String? origin;
      if (scope is QuestionIdsScope) {
        origin =
            selectedOrigin?.name ??
            (parentRoundId == null
                ? SelectedOrigin.selected.name
                : SelectedOrigin.retry.name);
      }
      if (parentRoundId != null) {
        final parent = await txn.query(
          'practice_rounds',
          columns: ['selectedOrigin'],
          where: 'id = ? AND bookId = ?',
          whereArgs: [parentRoundId, bookId],
        );
        if (parent.isEmpty) throw ArgumentError('Mismatched source round');
        if (scope is QuestionIdsScope &&
            questionIds != null &&
            selectedOrigin == null) {
          origin = parent.single['selectedOrigin'] as String? ?? origin;
        }
      }
      if (fresh && scope is! QuestionIdsScope) {
        await txn.update(
          'practice_rounds',
          {'status': 'ended', 'endedAt': now},
          where: "$sameScope AND status = 'active'",
          whereArgs: scopeArgs,
        );
      }
      final last =
          Sqflite.firstIntValue(
            await txn.rawQuery(
              "SELECT MAX(number) FROM practice_rounds WHERE $sameScope AND IFNULL(selectedOrigin, '') = ?",
              [...scopeArgs, origin ?? ''],
            ),
          ) ??
          0;
      final id = await txn.insert('practice_rounds', {
        'bookId': bookId,
        'scopeType': type,
        'selectedOrigin': origin,
        'nodeId': scope.nodeId,
        'number': last + 1,
        'parentRoundId': parentRoundId,
        'status': 'active',
        'startedAt': now,
        'lastActiveAt': now,
        'totalQuestions': ids.length,
      });
      await RoundStorage.freezeItems(txn, id, ids);
      return _read(txn, id);
    });
  }

  Future<RoundPaper> read(int roundId) async =>
      (await _db.database).transaction((txn) => _read(txn, roundId));

  static Future<RoundPaper> _read(DatabaseExecutor db, int roundId) async {
    final round = (await _summaries(db, 'r.id = ?', [roundId])).single;
    final rows = await db.rawQuery(
      '''
      SELECT i.questionId, i.draft,
             a.response, a.isCorrect, a.answeredAt,
             p.response AS previousResponse, p.isCorrect AS previousCorrect,
             p.answeredAt AS previousAt
      FROM practice_round_items i
      LEFT JOIN answer_attempts a ON a.id = i.attemptId
      LEFT JOIN answer_attempts p ON p.id = i.previousAttemptId
      WHERE i.roundId = ? ORDER BY i.position
    ''',
      [roundId],
    );
    if (rows.length != round.totalQuestions) {
      throw StateError('Incomplete practice paper');
    }
    final ids = <int>[];
    final answers = <int, UserAnswer>{};
    final previous = <int, UserAnswer>{};
    final drafts = <int, List<String>>{};
    for (final row in rows) {
      final id = row['questionId'] as int;
      ids.add(id);
      if (row['answeredAt'] != null) {
        answers[id] = UserAnswer.fromMap({...row, 'bookId': round.bookId});
      }
      if (row['previousAt'] != null) {
        previous[id] = UserAnswer.fromMap({
          'bookId': round.bookId,
          'questionId': id,
          'response': row['previousResponse'],
          'isCorrect': row['previousCorrect'],
          'answeredAt': row['previousAt'],
        });
      }
      if (row['draft'] case final String json) {
        drafts[id] = List<String>.from(jsonDecode(json) as List);
      }
    }
    return RoundPaper(
      round: round,
      questionIds: ids,
      answers: answers,
      previous: previous,
      drafts: drafts,
    );
  }

  Future<void> savePosition(int roundId, int index) async {
    final db = await _db.database;
    await db.update(
      'practice_rounds',
      {'currentIndex': index, 'lastActiveAt': _now},
      where: "id = ? AND status = 'active'",
      whereArgs: [roundId],
    );
  }

  Future<void> saveDraft(
    int roundId,
    int questionId,
    List<String> responses,
  ) async {
    final encoded = responses.isEmpty ? null : jsonEncode(responses);
    final db = await _db.database;
    await db.rawUpdate(
      '''
      UPDATE practice_round_items SET draft = ?
      WHERE roundId = ? AND questionId = ? AND attemptId IS NULL
        AND EXISTS (SELECT 1 FROM practice_rounds WHERE id = ? AND status = 'active')
    ''',
      [encoded, roundId, questionId, roundId],
    );
  }

  /// Commit the submission and return its comparison in the same snapshot.
  /// Another paper may have withdrawn the original baseline since open.
  Future<UserAnswer?> submit(int roundId, UserAnswer answer) async {
    final values = answer.toMap();
    final db = await _db.database;
    return db.transaction((txn) async {
      final items = await txn.rawQuery(
        '''
        SELECT r.scopeType, p.* FROM practice_rounds r
        JOIN practice_round_items i ON i.roundId = r.id
        LEFT JOIN answer_attempts p ON p.id = i.previousAttemptId
        WHERE r.id = ? AND r.bookId = ? AND r.status = 'active'
          AND i.questionId = ? AND i.attemptId IS NULL
      ''',
        [roundId, answer.bookId, answer.questionId],
      );
      if (items.isEmpty) throw StateError('Round item cannot be submitted');
      final id = await txn.insert('answer_attempts', {
        ...values,
        'roundId': roundId,
      });
      await txn.update(
        'practice_round_items',
        {'attemptId': id, 'draft': null},
        where: 'roundId = ? AND questionId = ?',
        whereArgs: [roundId, answer.questionId],
      );
      final type = items.single['scopeType'];
      if (type == 'book' || type == 'chapter') {
        await txn.insert(
          'user_answers',
          values,
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      final now = _now;
      await txn.update(
        'practice_rounds',
        {'lastActiveAt': now},
        where: 'id = ?',
        whereArgs: [roundId],
      );
      await RoundStorage.completeIfFinished(txn, roundId, now);
      return items.single['id'] == null
          ? null
          : UserAnswer.fromMap(items.single);
    });
  }

  Future<void> reset(int roundId, int questionId) async {
    final db = await _db.database;
    await db.transaction((txn) async {
      final items = await txn.rawQuery(
        '''
        SELECT i.position, a.id AS ownedAttempt
        FROM practice_round_items i
        LEFT JOIN answer_attempts a ON a.id = i.attemptId AND a.roundId = i.roundId
        WHERE i.roundId = ? AND i.questionId = ?
      ''',
        [roundId, questionId],
      );
      if (items.isEmpty) throw StateError('Unknown round item');
      final item = items.single;
      final updated = await txn.rawUpdate(
        '''
        UPDATE practice_rounds SET status = 'active', endedAt = NULL, lastActiveAt = ?,
          currentIndex = CASE WHEN status = 'completed' THEN ? ELSE currentIndex END
        WHERE id = ? AND (status = 'active' OR (status = 'completed'
          AND NOT EXISTS (
            SELECT 1 FROM practice_rounds newer
            WHERE newer.bookId = practice_rounds.bookId
              AND newer.scopeType = practice_rounds.scopeType
              AND newer.nodeId IS practice_rounds.nodeId
              AND newer.selectedOrigin IS practice_rounds.selectedOrigin
              AND newer.number > practice_rounds.number
          )))
      ''',
        [_now, item['position'], roundId],
      );
      if (updated != 1) throw StateError('Round has been archived');
      final result = await txn.rawUpdate(
        '''
        UPDATE practice_round_items
        SET attemptId = NULL, draft = NULL
        WHERE roundId = ? AND questionId = ?
      ''',
        [roundId, questionId],
      );
      if (result != 1) throw StateError('Unknown round item');
      if (item['ownedAttempt'] case final int attemptId) {
        await RoundStorage.withdrawReferences(txn, attemptId);
      }
    });
  }

  Future<void> end(int roundId) async {
    final db = await _db.database;
    final now = _now;
    await db.update(
      'practice_rounds',
      {'status': 'ended', 'endedAt': now, 'lastActiveAt': now},
      where: "id = ? AND status = 'active'",
      whereArgs: [roundId],
    );
  }

  Future<List<AnswerAttempt>> history(int questionId) async {
    final db = await _db.database;
    return db.transaction((txn) async {
      final rows = await txn.rawQuery(
        'SELECT * FROM ${RoundStorage.effectiveAttempts} WHERE questionId = ? ORDER BY id DESC',
        [questionId],
      );
      final rounds = await _summaries(
        txn,
        'r.id IN (SELECT roundId FROM ${RoundStorage.effectiveAttempts} WHERE questionId = ?)',
        [questionId],
      );
      final byId = {for (final r in rounds) r.id: r};
      return [
        for (final row in rows)
          AnswerAttempt(
            answer: UserAnswer.fromMap(row),
            round: byId[row['roundId']],
          ),
      ];
    });
  }

  /// Explicit confirmed removal of all study records, including exams and
  /// conversations. Starred questions belong to the bank and survive.
  Future<void> clearBookRecords(int bookId) async {
    final db = await _db.database;
    await db.transaction((txn) async {
      await UserAnswerRepository.clearProgress(txn, bookId);
      await txn.delete(
        'study_sessions',
        where: 'bookId = ?',
        whereArgs: [bookId],
      );
      await txn.rawDelete(
        '''
        DELETE FROM ai_chat_sessions WHERE questionId IN (
          SELECT id FROM questions WHERE bookId = ?
        )
      ''',
        [bookId],
      );
    });
  }
}
