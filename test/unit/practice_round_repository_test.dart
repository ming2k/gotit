import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/data/database/app_database.dart';
import 'package:gotit/data/database/round_storage.dart';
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

  test('restart restores fixed papers, syncs live review rounds, and isolates positions', () async {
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
    expect(wrong.round.isLiveReview, isTrue);
    expect(starred.round.isLiveReview, isTrue);
    expect(first.round.isLiveReview, isFalse);
    await rounds.submit(starred.round.id, answer(1, true));
    await rounds.savePosition(starred.round.id, 1);
    await rounds.saveDraft(starred.round.id, 2, ['live']);
    // Removing stars must preserve answered work and drafts. Answering 1
    // correctly still clears the untouched mistakes round.
    for (final id in [1, 2]) {
      await reviews.setStarred(1, id, false);
    }
    await app.close();
    await open();

    expect(await rounds.open(1, mistakes, fresh: true), isNull);
    expect(await rounds.open(1, stars, fresh: true), isNull);
    expect((await rounds.list(active: true)).length, 3);
    final savedStars = await rounds.read(starred.round.id);
    expect(savedStars.round.isActive, isTrue);
    expect(savedStars.questionIds, [1, 2]);
    expect(savedStars.answers[1]!.isCorrect, isTrue);
    expect(savedStars.drafts[2], ['live']);
    expect(await rounds.open(1, mistakes, roundId: wrong.round.id), isNull);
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
    expect(await RoundStorage.isConsistent(db), isTrue);
  });

  group('live review rounds (ADR-0028)', () {
    test('syncs pending additions and removals while retaining answered work and bookmark', () async {
      // Add extra questions including one with lower sortOrder to prove
      // newly appended live items append at the end in book order rather than
      // inserting behind the current bookmark.
      for (final (id, order) in [(6, 0), (7, 10), (8, 9)]) {
        await db.insert('questions', {
          'id': id,
          'bookId': 1,
          'nodeId': 'c',
          'sortOrder': order,
          'questionType': 'fill_blank',
        });
      }
      for (final id in [1, 2, 3]) {
        await reviews.setStarred(1, id, true);
      }
      final starred = (await rounds.open(1, stars))!;
      expect(starred.questionIds, [1, 2, 3]);
      await rounds.submit(starred.round.id, answer(1, true));
      await rounds.saveDraft(starred.round.id, 3, ['keep-me']);
      await rounds.savePosition(starred.round.id, 2);

      // Unstar answered 1 (kept) and untouched 2 (pruned); star 6, 7, 8.
      await reviews.setStarred(1, 1, false);
      await reviews.setStarred(1, 2, false);
      await reviews.setStarred(1, 7, true);
      await reviews.setStarred(1, 8, true);
      await reviews.setStarred(1, 6, true);

      final synced = (await rounds.open(1, stars))!;
      expect(synced.round.id, starred.round.id);
      expect(synced.round.number, 1);
      expect(synced.round.isActive, isTrue);
      // Kept: [1 (answered), 3 (draft)]. Added in book order: [6, 8, 7].
      expect(synced.questionIds, [1, 3, 6, 8, 7]);
      expect(synced.round.totalQuestions, 5);
      // Bookmark stayed on question 3, shifted from index 2 to index 1.
      expect(synced.round.currentIndex, 1);
      expect(synced.questionIds[synced.round.currentIndex], 3);
      expect(synced.answers[1]!.isCorrect, isTrue);
      expect(synced.drafts, {
        3: ['keep-me'],
      });
      expect(await RoundStorage.isConsistent(db), isTrue);

      await rounds.saveDraft(starred.round.id, 3, []);
      // Removing the currently bookmarked untouched item (3) advances to the
      // next surviving/appended question (6) at the same compacted index.
      await reviews.setStarred(1, 3, false);
      final advanced = (await rounds.open(1, stars))!;
      expect(advanced.questionIds, [1, 6, 8, 7]);
      expect(advanced.round.currentIndex, 1);
      expect(advanced.questionIds[advanced.round.currentIndex], 6);
      expect(await RoundStorage.isConsistent(db), isTrue);
    });

    test('mistakes round drops fixed untouched items, appends new misses and refreshes previous attempts', () async {
      final bank = (await rounds.open(1, book))!;
      await rounds.submit(bank.round.id, answer(1, false));
      await rounds.submit(bank.round.id, answer(2, false));
      final review = (await rounds.open(1, mistakes))!;
      expect(review.questionIds, [1, 2]);
      await rounds.submit(review.round.id, answer(1, true));
      await rounds.savePosition(review.round.id, 1);

      // In another round, answer 2 wrong again with a new response and miss 6.
      await db.insert('questions', {
        'id': 6,
        'bookId': 1,
        'nodeId': 'c',
        'sortOrder': 6,
        'questionType': 'fill_blank',
      });
      final secondBook = (await rounds.open(1, book, fresh: true))!;
      await rounds.submit(
        secondBook.round.id,
        const UserAnswer(
          questionId: 2,
          bookId: 1,
          responses: ['NEW_WRONG'],
          isCorrect: false,
          answeredAt: 900,
        ),
      );
      await rounds.submit(secondBook.round.id, answer(6, false));
      // Also answer 1 wrong again in whole-bank practice; already answered in
      // mistakes round 1, so it must not duplicate inside round 1.
      await rounds.submit(secondBook.round.id, answer(1, false));
      final beforeActivity = (await rounds.read(review.round.id))
          .round
          .lastActiveAt;

      // Listing/syncing must never bump review's lastActiveAt over book.
      await db.update(
        'practice_rounds',
        {'lastActiveAt': beforeActivity + 5000},
        where: 'id = ?',
        whereArgs: [secondBook.round.id],
      );
      expect((await rounds.mostRecentActive())!.id, secondBook.round.id);
      expect(
        (await rounds.read(review.round.id)).round.lastActiveAt,
        beforeActivity,
      );

      final synced = (await rounds.open(1, mistakes))!;
      expect(synced.round.id, review.round.id);
      expect(synced.questionIds, [1, 2, 6]);
      // Anchored item 1 keeps its original previousAttempt and round answer.
      expect(synced.answers[1]!.isCorrect, isTrue);
      expect(synced.previous[1]!.responses, ['B']);
      // Untouched item 2 refreshed its comparison pointer to the newer miss.
      expect(synced.previous[2]!.responses, ['NEW_WRONG']);
      // Newly appended item 6 captured its latest attempt.
      expect(synced.previous[6]!.isCorrect, isFalse);

      // Finish round 1 by answering 2 and 6 correctly; item 1 is still a
      // live mistake from secondBook, so opening mistakes next starts round 2.
      await rounds.submit(synced.round.id, answer(2, true));
      await rounds.submit(synced.round.id, answer(6, true));
      expect((await rounds.read(synced.round.id)).round.isCompleted, isTrue);
      final next = (await rounds.open(1, mistakes))!;
      expect(next.round.number, 2);
      expect(next.questionIds, [1]);
      expect(await RoundStorage.isConsistent(db), isTrue);
    });

    test('auto-completes when remaining untouched items clear and starts next round if answered items stay wrong', () async {
      final bank = (await rounds.open(1, book))!;
      await rounds.submit(bank.round.id, answer(1, false));
      await rounds.submit(bank.round.id, answer(2, false));
      final first = (await rounds.open(1, mistakes))!;
      // Answer 1 wrong inside mistakes round 1; leave 2 untouched.
      await rounds.submit(first.round.id, answer(1, false));
      // Fix 2 in a fresh whole-bank round.
      final secondBook = (await rounds.open(1, book, fresh: true))!;
      await rounds.submit(secondBook.round.id, answer(2, true));

      // Listing reconciles mistakes round 1 into completed (1/1, 0%).
      final active = await rounds.list(bookId: 1, active: true);
      expect(active.map((r) => r.id), [secondBook.round.id]);
      final finished = await rounds.read(first.round.id);
      expect(finished.round.isCompleted, isTrue);
      expect(finished.round.endedAt, isNotNull);
      expect(finished.questionIds, [1]);
      expect(finished.round.progress.accuracy, 0);

      // Opening mistakes now starts round 2 for still-wrong item 1.
      final next = (await rounds.open(1, mistakes))!;
      expect(next.round.number, 2);
      expect(next.questionIds, [1]);
      expect(await RoundStorage.isConsistent(db), isTrue);
    });

    test('deletes empty untouched review rounds and keeps numbering clean, while replacing untouched items in place when new ones exist', () async {
      await reviews.setStarred(1, 1, true);
      final r1 = (await rounds.open(1, stars))!;
      expect(r1.round.number, 1);

      // Swap untouched 1 for newly starred 2: round 1 updates in place.
      await reviews.setStarred(1, 1, false);
      await reviews.setStarred(1, 2, true);
      final swapped = (await rounds.open(1, stars))!;
      expect(swapped.round.id, r1.round.id);
      expect(swapped.round.number, 1);
      expect(swapped.questionIds, [2]);
      expect(swapped.round.currentIndex, 0);

      // Removing all stars from an untouched round deletes the empty shell.
      await reviews.setStarred(1, 2, false);
      expect(await rounds.list(bookId: 1), isEmpty);
      expect(await rounds.mostRecentActive(), isNull);
      expect(await rounds.lastNumbers(), isEmpty);
      expect(await rounds.open(1, stars, roundId: r1.round.id), isNull);

      // Starring again cleanly begins at round 1.
      await reviews.setStarred(1, 3, true);
      final restarted = (await rounds.open(1, stars))!;
      expect(restarted.round.number, 1);
      expect(restarted.questionIds, [3]);
      expect(await RoundStorage.isConsistent(db), isTrue);
    });

    test('keeps reset items anchored so answer_attempts round references stay consistent', () async {
      await reviews.setStarred(1, 1, true);
      await reviews.setStarred(1, 2, true);
      final paper = (await rounds.open(1, stars))!;
      await rounds.submit(paper.round.id, answer(1, false));
      await rounds.reset(paper.round.id, 1);
      await reviews.setStarred(1, 1, false);
      await reviews.setStarred(1, 2, false);

      final synced = (await rounds.open(1, stars))!;
      expect(synced.round.id, paper.round.id);
      expect(synced.round.isActive, isTrue);
      expect(synced.questionIds, [1]);
      expect(synced.answers, isEmpty);
      expect(synced.previous, isEmpty);
      expect(await RoundStorage.isConsistent(db), isTrue);
    });

    test('explicit repeat of a historical review round stays fixed even as live membership changes', () async {
      await reviews.setStarred(1, 1, true);
      await reviews.setStarred(1, 2, true);
      final first = (await rounds.open(1, stars))!;
      await rounds.submit(first.round.id, answer(1, false));
      await rounds.submit(first.round.id, answer(2, true));

      // Guard: repeating a review paper requires parentRoundId.
      await expectLater(
        rounds.open(1, stars, fresh: true, questionIds: [1, 2]),
        throwsArgumentError,
      );

      await reviews.setStarred(1, 1, false);
      await reviews.setStarred(1, 2, false);
      await reviews.setStarred(1, 3, true);
      final repeat = (await rounds.open(
        1,
        stars,
        fresh: true,
        parentRoundId: first.round.id,
        questionIds: first.questionIds,
      ))!;
      expect(repeat.round.isLiveReview, isFalse);
      expect(repeat.questionIds, [1, 2]);
      expect(await rounds.open(1, stars, fresh: true), isNotNull);

      // Create another repeat when live stars are completely empty and verify
      // it stays untouched across syncs and failed empty fresh replacements.
      await reviews.setStarred(1, 3, false);
      final frozenRepeat = (await rounds.open(
        1,
        stars,
        fresh: true,
        parentRoundId: first.round.id,
        questionIds: first.questionIds,
      ))!;
      expect(await rounds.open(1, stars, fresh: true), isNull);
      final resumed = (await rounds.open(1, stars))!;
      expect(resumed.round.id, frozenRepeat.round.id);
      expect(resumed.questionIds, [1, 2]);
      expect(await RoundStorage.isConsistent(db), isTrue);
    });

    test(
      'large dynamic review sync handles >1000 removals and additions safely',
      () async {
        final batch = db.batch();
        for (var i = 6; i <= 2300; i++) {
          batch.insert('questions', {
            'id': i,
            'bookId': 1,
            'sortOrder': i,
            'questionType': 'fill_blank',
          });
          if (i <= 1150) {
            batch.insert('starred_questions', {
              'questionId': i,
              'bookId': 1,
              'starredAt': i,
            });
          }
        }
        await batch.commit(noResult: true);
        final paper = (await rounds.open(1, stars))!;
        expect(paper.questionIds, hasLength(1145));
        await rounds.submit(paper.round.id, answer(6, true));
        await rounds.savePosition(paper.round.id, 1144);

        // Unstar all 1145 initial items and star 1150 new items (1151..2300).
        await db.delete('starred_questions', where: 'bookId = 1');
        final nextStars = db.batch();
        for (var i = 1151; i <= 2300; i++) {
          nextStars.insert('starred_questions', {
            'questionId': i,
            'bookId': 1,
            'starredAt': i,
          });
        }
        await nextStars.commit(noResult: true);

        final synced = (await rounds.open(1, stars))!;
        expect(synced.round.id, paper.round.id);
        expect(synced.questionIds, hasLength(1151));
        expect(synced.questionIds.first, 6);
        expect(synced.questionIds[1], 1151);
        expect(synced.questionIds.last, 2300);
        // Old index pointed at removed last item; advances to first added item.
        expect(synced.round.currentIndex, 1);
        expect(await RoundStorage.isConsistent(db), isTrue);
      },
    );
  });

  test(
    'undoing the only miss preserves another round’s unfinished draft',
    () async {
      final bank = (await rounds.open(1, book))!.round;
      await rounds.submit(bank.id, answer(1, false));
      final queue = (await rounds.open(1, mistakes))!.round;
      await rounds.saveDraft(queue.id, 1, ['partial']);
      await rounds.reset(bank.id, 1);
      await app.close();
      await open();
      expect(await reviews.getQuestions(1, ReviewSet.mistakes), isEmpty);
      final resumed = (await rounds.open(1, mistakes))!;
      expect(resumed.round.id, queue.id);
      expect(resumed.drafts[1], ['partial']);
      expect(resumed.previous, isEmpty);
      await rounds.submit(queue.id, answer(1, true));
      expect((await rounds.history(1)).single.round!.id, queue.id);
      expect(await ordinary.getUserAnswer(1), isNull);
      expect(await RoundStorage.isConsistent(db), isTrue);
    },
  );

  test('repeated resets keep the original baseline, ordinary progress and review separate', () async {
    final first = (await rounds.open(1, book))!.round;
    await rounds.submit(first.id, answer(1, false).copyWith(answeredAt: 999));
    final review = (await rounds.open(1, mistakes))!.round;
    await rounds.submit(review.id, answer(1, true));
    final next = (await rounds.open(1, book, fresh: true))!.round;
    for (final grade in [false, true]) {
      await rounds.submit(next.id, answer(1, grade).copyWith(answeredAt: 1));
      await rounds.reset(next.id, 1);
      await app.close();
      await open();
      final resumed = await rounds.read(next.id);
      expect(resumed.answers, isEmpty);
      expect(resumed.previous[1]!.isCorrect, isTrue);
      expect((await ordinary.getLatestAnswers(1))[1]!.isCorrect, isTrue);
      expect((await ordinary.getUserAnswer(1))!.answeredAt, 999);
      expect((await ordinary.getProgressSummaries([1]))[1]!.accuracy, 0);
      expect((await ordinary.getNodeProgressSummaries(1))['c']!.accuracy, 0);
      expect((await reviews.getCounts())[1]!.mistakes, 0);
      expect((await reviews.getCounts())[1]!.everWrong, 1);
    }
    await rounds.submit(next.id, answer(1, true));
    await rounds.reset(review.id, 1);
    // A newer answer cannot become the earlier comparison of its own paper.
    expect((await rounds.read(next.id)).previous[1]!.answeredAt, 999);
    expect((await ordinary.getUserAnswer(1))!.isCorrect, isTrue);
    await rounds.reset(next.id, 1);
    expect((await reviews.getQuestions(1, ReviewSet.mistakes)).single.id, 1);
    expect((await rounds.history(1)).single.round!.id, first.id);
    expect((await rounds.open(1, chapter))!.previous[1]!.answeredAt, 999);
    expect(await RoundStorage.isConsistent(db), isTrue);
  });

  test('resetting older ordinary work keeps newer grades and independent flashcards', () async {
    final bank = (await rounds.open(1, book))!.round;
    await rounds.submit(bank.id, answer(1, false));
    await rounds.submit(bank.id, answer(3, null));
    final section = (await rounds.open(1, chapter))!.round;
    await rounds.submit(section.id, answer(1, true));
    await rounds.reset(bank.id, 1);
    expect((await ordinary.getUserAnswer(1))!.isCorrect, isTrue);
    expect((await rounds.read(section.id)).previous[1], isNull);
    expect((await reviews.getCounts())[1]!.everWrong, 0);
    await rounds.reset(bank.id, 3);
    expect(await rounds.history(3), isEmpty);
    expect((await ordinary.getUserAnswers(1)).keys, [1]);
    expect((await rounds.read(section.id)).previous, isEmpty);
    expect(
      (await rounds.open(1, const QuestionIdsScope([1, 3])))!.previous.keys,
      [1],
    );
  });

  test('failed ordinary rollback preserves completed paper, references and bookmark', () async {
    final bank = (await rounds.open(1, book))!.round;
    for (final id in [1, 2, 3]) {
      await rounds.submit(bank.id, answer(id, id == 3 ? null : false));
    }
    final section = (await rounds.open(1, chapter))!.round;
    await db.execute('''
      CREATE TRIGGER reject_undo BEFORE DELETE ON user_answers
      BEGIN SELECT RAISE(ABORT, 'cannot undo'); END
    ''');
    await expectLater(
      rounds.reset(bank.id, 2),
      throwsA(isA<DatabaseException>()),
    );
    final unchanged = await rounds.read(bank.id);
    expect(unchanged.round.isCompleted, isTrue);
    expect(unchanged.round.currentIndex, 0);
    expect(unchanged.answers[2]!.isCorrect, isFalse);
    expect((await rounds.read(section.id)).previous[2]!.isCorrect, isFalse);
    expect((await ordinary.getUserAnswer(2))!.isCorrect, isFalse);
    await db.execute('DROP TRIGGER reject_undo');
    await rounds.reset(bank.id, 2);
    final reopened = await rounds.read(bank.id);
    expect(reopened.round.isActive, isTrue);
    expect(reopened.round.currentIndex, 1);
    expect((await rounds.read(section.id)).previous[2], isNull);
    expect(await RoundStorage.isConsistent(db), isTrue);
  });

  test(
    'reset keeps raw grades but only the final submission represents a round',
    () async {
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
      expect(retry.previous, isEmpty);
      expect(retry.answers.keys, [2, 3]);
      expect(retry.round.progress.accuracy, 100);
      expect(await ordinary.getUserAnswer(1), isNull);
      expect(
        (await ordinary.getLatestAnswers(1)).keys,
        unorderedEquals([2, 3]),
      );
      expect(await rounds.history(1), isEmpty);
      expect((await reviews.getCounts())[1]!.mistakes, 0);
      expect((await reviews.getCounts())[1]!.everWrong, 0);
      expect(await reviews.getEverWrongQuestions(1), isEmpty);
      expect(await rounds.open(1, mistakes), isNull);
      expect((await app.getDatabaseStats())['answers'], 2);
      await rounds.submit(round.id, answer(1, true));
      expect((await rounds.history(1)).single.answer.isCorrect, isTrue);
      expect((await reviews.getCounts())[1]!.everWrong, 0);
      final raw = await db.query(
        'answer_attempts',
        where: 'questionId = 1',
        orderBy: 'id',
      );
      expect(raw.map((e) => e['isCorrect']), [0, 1]);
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
    },
  );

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
