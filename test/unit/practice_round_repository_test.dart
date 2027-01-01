import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/data/database/app_database.dart';
import 'package:gotit/data/models/practice_round.dart';
import 'package:gotit/data/models/practice_scope.dart';
import 'package:gotit/data/models/user_answer.dart';
import 'package:gotit/data/repositories/practice_round_repository.dart';
import 'package:gotit/data/repositories/review_repository.dart';
import 'package:gotit/data/repositories/user_answer_repository.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../support/sqlite.dart';

void main() {
  setUpAll(useFfiSqlite);

  late Directory dir;
  late AppDatabase app;
  late Database db;
  late PracticeRoundRepository rounds;
  late ReviewRepository reviews;
  late UserAnswerRepository ordinary;

  Future<void> open() async {
    app = AppDatabase(
      factory: databaseFactoryFfi,
      path: p.join(dir.path, 'quiz.db'),
    );
    db = await app.database;
    rounds = PracticeRoundRepository(app);
    reviews = ReviewRepository(app);
    ordinary = UserAnswerRepository(app);
  }

  const book = BookScope();
  const chapter = ChapterScope('c');
  const mistakes = ReviewScope(ReviewSet.mistakes);
  const stars = ReviewScope(ReviewSet.starred);
  UserAnswer answer(int id, bool? correct) => UserAnswer(
    questionId: id,
    bookId: 1,
    answeredAt: 500,
    responses: correct == null ? [] : [correct ? 'A' : 'B'],
    isCorrect: correct,
  );

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('gotit-round-');
    await open();
    for (var i = 1; i <= 2; i++) {
      await db.insert('books', {
        'id': i,
        'contentHash': 'h$i',
        'sourceName': 'b$i',
        'createdAt': 0,
        'updatedAt': 0,
      });
    }
    await db.insert('nodes', {
      'id': 'c',
      'title': 'Chapter',
      'bookId': 1,
      'depth': 0,
      'sortOrder': 0,
    });
    for (var i = 1; i <= 5; i++) {
      await db.insert('questions', {
        'id': i,
        'bookId': i == 5 ? 2 : 1,
        'nodeId': i == 5 ? null : 'c',
        'sortOrder': i,
        'questionType': switch (i) {
          3 => 'flashcard',
          4 => 'passage',
          _ => 'fill_blank',
        },
      });
    }
  });

  tearDown(() async {
    await app.close();
    await dir.delete(recursive: true);
  });

  test(
    'existing v5 papers keep their keys and use scope-local one-based numbers',
    () async {
      final baseline = (await rounds.open(1, book))!.round;
      await rounds.submit(baseline.id, answer(1, false));
      await rounds.submit(baseline.id, answer(2, true));
      await rounds.submit(baseline.id, answer(3, null));
      final repeat = (await rounds.open(
        1,
        book,
        parentRoundId: baseline.id,
      ))!.round;
      await rounds.saveDraft(repeat.id, 1, ['draft']);
      await rounds.savePosition(repeat.id, 1);
      // Emulate an existing installation with stored numbers 0 and 1.
      await db.rawUpdate(
        'UPDATE practice_rounds SET number = number - 1 WHERE id = ?',
        [baseline.id],
      );
      await db.rawUpdate(
        'UPDATE practice_rounds SET number = number - 1 WHERE id = ?',
        [repeat.id],
      );
      await db.update(
        'answer_attempts',
        {'roundId': null},
        where: 'roundId = ?',
        whereArgs: [baseline.id],
      );
      await app.close();
      await open();

      final recent = (await rounds.mostRecentActive())!;
      expect(recent.id, repeat.id);
      expect(recent.number, 2);
      expect((await rounds.list(active: true)).single.number, 2);
      expect((await rounds.list(active: false)).single.number, 1);
      final resumed = (await rounds.open(1, book))!;
      expect(resumed.round.id, repeat.id);
      expect(resumed.round.number, 2);
      expect(resumed.round.currentIndex, 1);
      expect(resumed.drafts[1], ['draft']);
      expect(resumed.previous[1]!.isCorrect, isFalse);
      expect((await rounds.open(1, chapter))!.round.number, 1);
      expect((await rounds.open(1, mistakes))!.round.number, 1);
      expect((await rounds.open(2, book))!.round.number, 1);
      expect(await rounds.lastNumbers(), {
        (1, book): 2,
        (1, mistakes): 1,
        (2, book): 1,
      });

      await rounds.submit(repeat.id, answer(1, true));
      await rounds.submit(repeat.id, answer(2, true));
      await rounds.submit(repeat.id, answer(3, null));
      final completed = (await rounds.read(repeat.id)).round;
      final earlier = (await rounds.comparisonBase(completed))!;
      expect(earlier.round.id, baseline.id);
      expect(earlier.round.number, 1);
      expect(earlier.round.progress.accuracy, 50);
      expect(completed.progress.accuracy, 100);
      final history = await rounds.history(1);
      expect(history.first.round!.number, 2);
      expect(history.last.answer.isCorrect, isFalse);
      final fresh = (await rounds.open(1, book, fresh: true))!;
      expect(fresh.round.number, 3);
      expect((await rounds.lastNumbers())[(1, book)], 3);
      final stored = await db.query(
        'practice_rounds',
        columns: ['number'],
        where: "bookId = 1 AND scopeType = 'book'",
        orderBy: 'id',
      );
      expect(stored.map((row) => row['number']), [0, 1, 2]);
    },
  );

  test(
    'comparison selects the named parent or latest identical set and origin',
    () async {
      Future<PracticeRound> finish(
        List<int> ids, {
        int? parent,
        SelectedOrigin? origin,
      }) async {
        final paper = (await rounds.open(
          1,
          QuestionIdsScope(ids),
          parentRoundId: parent,
          questionIds: ids,
          selectedOrigin: origin,
        ))!;
        for (final id in ids) {
          await rounds.submit(
            paper.round.id,
            answer(id, id == 3 ? null : true),
          );
        }
        return (await rounds.read(paper.round.id)).round;
      }

      final first = await finish([1, 2], origin: SelectedOrigin.search);
      final other = await finish([1, 2], origin: SelectedOrigin.testMistakes);
      expect(other.number, 1);
      expect(await rounds.comparisonBase(other), isNull);
      final second = await finish([2, 1], origin: SelectedOrigin.search);
      expect((await rounds.comparisonBase(second))!.round.id, first.id);
      final different = await finish([2, 3], origin: SelectedOrigin.search);
      expect(await rounds.comparisonBase(different), isNull);
      final fourth = await finish([1, 2], parent: first.id);
      expect(fourth.selectedOrigin, SelectedOrigin.search);
      expect(fourth.number, 4);
      expect((await rounds.comparisonBase(fourth))!.round.id, first.id);
      final stats = await app.getDatabaseStats();
      expect(stats['sessions'], 5);
      expect(stats['answers'], 10);
      expect(await rounds.lastNumbers(), isEmpty);
      await rounds.open(1, book);
      await rounds.open(1, chapter);
      await rounds.open(1, book, fresh: true);
      expect(await rounds.lastNumbers(), {(1, book): 2});
    },
  );

  test('restart restores fixed papers, comparison answers, drafts and independent positions', () async {
    final first = (await rounds.open(1, book))!;
    expect(first.questionIds, [1, 2, 3]);
    await rounds.submit(first.round.id, answer(1, false));
    await rounds.savePosition(first.round.id, 2);
    final second = (await rounds.open(1, chapter))!;
    expect(second.answers, isEmpty);
    expect(second.round.chapterTitle, 'Chapter');
    await rounds.saveDraft(second.round.id, 1, ['draft']);
    await reviews.setStarred(1, 1, true);
    await reviews.setStarred(1, 2, true);
    final wrong = (await rounds.open(1, mistakes))!;
    final starred = (await rounds.open(1, stars))!;
    expect(wrong.questionIds, [1]);
    expect(wrong.previous[1]!.isCorrect, isFalse);
    await rounds.submit(starred.round.id, answer(1, true));
    await rounds.savePosition(starred.round.id, 1);
    await rounds.saveDraft(starred.round.id, 2, ['live']);
    for (final id in [1, 2]) {
      await reviews.setStarred(1, id, false);
    }
    await app.close();
    await open();

    expect((await rounds.mostRecentActive())!.id, starred.round.id);
    expect(await rounds.open(1, mistakes, fresh: true), isNull);
    expect(await rounds.open(1, stars, fresh: true), isNull);
    expect((await rounds.list(active: true)).length, 4);
    final snapshot = (await rounds.open(1, stars))!;
    expect(snapshot.questionIds, [1, 2]);
    expect(snapshot.round.id, starred.round.id);
    expect(snapshot.round.currentIndex, 1);
    expect(snapshot.round.progress.studiedCount, 1);
    expect(snapshot.answers[1]!.isCorrect, isTrue);
    expect(snapshot.drafts[2], ['live']);
    final restored = (await rounds.open(1, mistakes))!;
    expect(restored.previous[1]!.isCorrect, isFalse);
    expect(restored.answers, isEmpty);
    expect((await rounds.open(1, chapter))!.drafts[1], ['draft']);
    expect((await rounds.open(1, book))!.round.currentIndex, 2);
    expect((await ordinary.getUserAnswer(1))!.isCorrect, isFalse);
    expect((await ordinary.getLatestAnswers(1))[1]!.isCorrect, isTrue);
    final counts = (await reviews.getCounts())[1]!;
    expect(counts.mistakes, 0);
    expect(counts.everWrong, 1);
    expect((await reviews.getEverWrongQuestions(1)).single.id, 1);
    expect((await reviews.getQuestions(1, ReviewSet.mistakes)), isEmpty);
    expect(await db.query('study_sessions'), isEmpty);
  });

  test('completed, reset and repeated papers retain immutable attempts and original grades', () async {
    final round = (await rounds.open(1, book))!.round;
    await rounds.submit(round.id, answer(1, false));
    await rounds.submit(round.id, answer(2, true));
    await rounds.submit(round.id, answer(3, null));
    final original = (await rounds.read(round.id)).round;
    expect(original.isCompleted, isTrue);
    expect(original.progress.accuracy, 50);
    expect(original.progress.viewedCount, 1);
    await rounds.savePosition(round.id, 2);
    await rounds.saveDraft(round.id, 1, ['stale']);
    expect((await rounds.read(round.id)).round.currentIndex, 0);
    expect((await rounds.read(round.id)).drafts, isEmpty);
    await rounds.reset(round.id, 1);
    await rounds.reset(round.id, 1);
    final retry = await rounds.read(round.id);
    expect(retry.round.isActive, isTrue);
    expect(retry.previous[1]!.isCorrect, isFalse);
    expect(retry.answers.keys, [2, 3]);
    expect((await reviews.getCounts())[1]!.mistakes, 1);
    await rounds.submit(round.id, answer(1, true));
    expect((await rounds.history(1)).map((e) => e.answer.isCorrect), [
      true,
      false,
    ]);
    final next = (await rounds.open(
      1,
      book,
      fresh: true,
      parentRoundId: round.id,
      questionIds: retry.questionIds,
    ))!;
    expect(next.answers, isEmpty);
    expect(next.previous[1]!.isCorrect, isTrue);
    expect(next.round.number, 2);
    expect(next.round.parentRoundId, round.id);
    await expectLater(rounds.reset(round.id, 1), throwsStateError);
    await rounds.submit(next.round.id, answer(1, false));
    final archived = (await rounds.open(1, book, roundId: round.id))!;
    expect(archived.answers[1]!.isCorrect, isTrue);
    expect(archived.round.progress.accuracy, 100);
    expect((await rounds.mostRecentActive())!.id, next.round.id);
    expect((await reviews.getCounts())[1]!.mistakes, 1);
  });

  test(
    'failed submissions and replacements roll back every affected table',
    () async {
      final first = (await rounds.open(1, book))!;
      await rounds.saveDraft(first.round.id, 1, ['before']);
      await db.execute('''
      CREATE TRIGGER reject_grade BEFORE INSERT ON user_answers
      BEGIN SELECT RAISE(ABORT, 'failed grade'); END
    ''');
      await expectLater(
        rounds.submit(first.round.id, answer(1, false)),
        throwsA(isA<DatabaseException>()),
      );
      expect(await rounds.history(1), isEmpty);
      expect((await rounds.read(first.round.id)).drafts[1], ['before']);
      await db.execute('DROP TRIGGER reject_grade');
      await rounds.submit(first.round.id, answer(1, true));
      await expectLater(
        rounds.submit(first.round.id, answer(1, false)),
        throwsStateError,
      );
      expect(await rounds.history(1), hasLength(1));
      await db.execute('''
      CREATE TRIGGER reject_item BEFORE INSERT ON practice_round_items
      WHEN NEW.position = 1 BEGIN SELECT RAISE(ABORT, 'failed paper'); END
    ''');
      await expectLater(
        rounds.open(1, book, fresh: true),
        throwsA(isA<DatabaseException>()),
      );
      expect((await rounds.list()).single.isActive, isTrue);
      expect((await rounds.read(first.round.id)).answers[1]!.isCorrect, isTrue);
      await db.execute('DROP TRIGGER reject_item');
      final next = (await rounds.open(1, book, fresh: true))!;
      expect(next.round.number, 2);
      expect((await rounds.list(active: false)).single.isCompleted, isFalse);
      await expectLater(
        rounds.submit(first.round.id, answer(2, true)),
        throwsStateError,
      );
      await rounds.end(next.round.id);
      expect(await rounds.mostRecentActive(), isNull);
    },
  );

  test(
    'selected sets preserve order and cannot adopt another bank or passage',
    () async {
      const selection = QuestionIdsScope([2, 1, 2]);
      final selected = (await rounds.open(1, selection))!;
      final second = (await rounds.open(1, selection))!;
      expect(selected.questionIds, [2, 1]);
      expect(selected.round.id, isNot(second.round.id));
      expect(await rounds.list(active: true), hasLength(2));
      await rounds.submit(selected.round.id, answer(1, false));
      expect(
        (await rounds.open(
          1,
          selection,
          roundId: selected.round.id,
        ))!.answers[1]!.isCorrect,
        isFalse,
      );
      for (final invalid in [4, 5, 99]) {
        await expectLater(
          rounds.open(1, QuestionIdsScope([invalid])),
          throwsArgumentError,
        );
      }
      await expectLater(
        rounds.open(2, book, parentRoundId: selected.round.id),
        throwsArgumentError,
      );
      await expectLater(
        rounds.open(2, selection, roundId: selected.round.id),
        throwsStateError,
      );
      expect((await ordinary.getUserAnswers(1)), isEmpty);
    },
  );

  test(
    'clear records is atomic, preserves stars and only affects the chosen bank',
    () async {
      await reviews.setStarred(1, 1, true);
      final paper = (await rounds.open(1, book))!;
      await rounds.submit(paper.round.id, answer(1, true));
      await rounds.open(2, book);
      await rounds.open(1, stars);
      await db.insert('ai_chat_sessions', {'questionId': 1, 'createdAt': 0});
      await db.execute('''
      CREATE TRIGGER reject_clear BEFORE DELETE ON ai_chat_sessions
      BEGIN SELECT RAISE(ABORT, 'failed clear'); END
    ''');
      await expectLater(
        rounds.clearBookRecords(1),
        throwsA(isA<DatabaseException>()),
      );
      expect(await rounds.list(bookId: 1), hasLength(2));
      expect(await rounds.history(1), hasLength(1));
      await db.execute('DROP TRIGGER reject_clear');
      await rounds.clearBookRecords(1);
      expect((await rounds.list()).single.bookId, 2);
      expect(await rounds.history(1), isEmpty);
      expect(await reviews.getStarredIds(1), {1});
      expect(await db.query('ai_chat_sessions'), isEmpty);
      expect(await db.query('practice_round_items'), hasLength(1));
      await db.delete('books');
      expect(await db.query('practice_rounds'), isEmpty);
      expect(await db.query('practice_round_items'), isEmpty);
      expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
    },
  );

  test('large frozen sets and repeat submissions do not depend on SQLite parameter limits', () async {
    final batch = db.batch();
    for (var i = 6; i <= 2050; i++) {
      batch.insert('questions', {
        'id': i,
        'bookId': 1,
        'questionType': 'fill_blank',
      });
    }
    await batch.commit(noResult: true);
    final paper = (await rounds.open(1, book))!;
    final copy = (await rounds.open(
      1,
      book,
      fresh: true,
      questionIds: paper.questionIds,
    ))!;
    expect(copy.questionIds, hasLength(2048));
    expect(copy.questionIds, paper.questionIds);
    expect(copy.round.number, 2);
    await app.clearAll();
    expect(await rounds.list(), isEmpty);
  });
}
