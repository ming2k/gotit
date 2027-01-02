import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/data/database/app_database.dart';
import 'package:gotit/data/database/bank_transfer.dart';
import 'package:gotit/data/database/round_storage.dart';
import 'package:gotit/data/models/practice_scope.dart';
import 'package:gotit/data/models/question.dart';
import 'package:gotit/data/models/study_session.dart';
import 'package:gotit/data/models/test_snapshot.dart';
import 'package:gotit/data/models/user_answer.dart';
import 'package:gotit/data/repositories/practice_round_repository.dart';
import 'package:gotit/data/repositories/review_repository.dart';
import 'package:gotit/data/repositories/study_session_repository.dart';
import 'package:gotit/data/repositories/user_answer_repository.dart';
import 'package:gotit/ui/screens/test/test_attempt.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../support/sqlite.dart';

void main() {
  setUpAll(useFfiSqlite);

  late Directory dir;
  late Database source;
  late Database target;
  late AppDatabase local;

  Future<AppDatabase> library(String name) async {
    final app = AppDatabase(
      factory: databaseFactoryFfi,
      path: p.join(dir.path, name),
    );
    addTearDown(app.close);
    return app;
  }

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('gotit-bank-');
    addTearDown(() => dir.delete(recursive: true));
    source = await (await library('source.db')).database;
    local = await library('local.db');
    target = await local.database;
  });

  Future<void> seed(Database db, String hash) async {
    await db.insert('books', {
      'id': 1,
      'contentHash': hash,
      'sourceName': '$hash.ezp',
      'totalQuestions': 2,
      'totalNodes': 2,
      'createdAt': 1,
      'updatedAt': 2,
    });
    for (final id in ['root', 'child']) {
      await db.insert('nodes', {
        'id': id,
        'parentId': id == 'root' ? null : 'root',
        'bookId': 1,
        'title': '$hash-$id',
        'sortOrder': 1,
        'depth': id == 'root' ? 0 : 1,
      });
    }
    // A lower child ID than its parent exercises two-pass hierarchy copying.
    for (final id in [3, 1, 2]) {
      await db.insert('questions', {
        'id': id,
        'bookId': 1,
        'nodeId': 'child',
        'parentId': id == 1 ? 3 : null,
        'questionType': id == 3 ? 'passage' : 'fill_blank',
        'content': '$hash-$id',
        'sortOrder': id,
        'answer': '["correct"]',
      });
    }
    final app = AppDatabase.attach(db);
    final rounds = PracticeRoundRepository(app);
    final answers = UserAnswerRepository(app);
    final sessions = StudySessionRepository(app);
    const result = UserAnswer(
      bookId: 1,
      questionId: 1,
      responses: ['old'],
      isCorrect: false,
      answeredAt: 11,
    );
    await answers.saveUserAnswer(1, 1, result);
    await ReviewRepository(app).setStarred(1, 1, true);
    final original = (await rounds.open(1, const ChapterScope('child')))!.round;
    await rounds.submit(original.id, result.copyWith(responses: ['first']));
    await rounds.end(original.id);
    final repeat = (await rounds.open(
      1,
      const ChapterScope('child'),
      parentRoundId: original.id,
    ))!.round;
    await rounds.savePosition(repeat.id, 1);
    await rounds.saveDraft(repeat.id, 2, ['pending']);
    await rounds.submit(
      repeat.id,
      result.copyWith(responses: ['correct'], isCorrect: true),
    );

    await sessions.saveSession(
      const StudySession(
        bookId: 1,
        nodeId: 'child',
        mode: 'Practice',
        startTime: 20,
        lastActiveTime: 21,
        currentIndex: 1,
        totalQuestions: 2,
      ),
    );
    final exam = await sessions.saveSession(
      const StudySession(
        bookId: 1,
        nodeId: 'child',
        mode: 'Test',
        startTime: 22,
        lastActiveTime: 23,
        totalQuestions: 2,
      ),
      paper: [
        Question(
          id: 1,
          bookId: 1,
          nodeId: 'child',
          parentId: 3,
          parentContent: '$hash passage',
          content: 'archived',
        ),
        const Question(
          id: 2,
          bookId: 1,
          nodeId: 'child',
          content: 'unanswered',
        ),
      ],
    );
    await sessions.saveTestSnapshot(
      sessionId: exam,
      bookId: 1,
      answers: const {1: result},
      currentIndex: 1,
      elapsedSeconds: 32,
      submit: true,
    );
    final chat = await db.insert('ai_chat_sessions', {
      'questionId': 1,
      'createdAt': 32,
      'lastScrollOffset': 81,
    });
    await db.insert('ai_chat_history', {
      'sessionId': chat,
      'text': '$hash reply',
      'isUser': 0,
      'timestamp': 33,
      'isInterrupted': 1,
    });
  }

  Future<Map<String, List<Map<String, Object?>>>> contents(Database db) async =>
      {
        for (final table in AppDatabase.tablesInDropOrder)
          table: await db.query(table, orderBy: 'rowid'),
      };

  Future<int> copy({bool replace = false}) => BankTransfer.copy(
    source: source,
    target: target,
    bookId: 1,
    replace: replace,
  );

  test('one-bank snapshot reopens and restores over overlapping IDs', () async {
    await seed(source, 'selected');
    await seed(target, 'local');
    final before = await contents(target);
    await source.insert('books', {
      'id': 2,
      'contentHash': 'other',
      'sourceName': 'other',
      'createdAt': 1,
      'updatedAt': 2,
    });
    await source.insert('questions', {
      'id': 4,
      'bookId': 2,
      'questionType': 'fill_blank',
      'content': 'private',
    });
    final unrelatedChat = await source.insert('ai_chat_sessions', {
      'questionId': 4,
      'createdAt': 34,
    });
    await source.insert('ai_chat_history', {
      'sessionId': unrelatedChat,
      'text': 'private',
      'isUser': 1,
      'timestamp': 35,
    });
    await source.execute('ALTER TABLE questions ADD COLUMN unexpected TEXT');
    final snapshot = await library('export.db');
    final export = await snapshot.database;
    final id = await source.transaction(
      (txn) => BankTransfer.copy(source: txn, target: export, bookId: 1),
    );
    expect(await export.query('books'), hasLength(1));
    expect(await export.query('questions'), hasLength(3));
    expect(
      (await export.query('ai_chat_history')).single['text'],
      'selected reply',
    );
    await snapshot.close();
    final reopened = await databaseFactoryFfi.openDatabase(
      snapshot.path!,
      options: OpenDatabaseOptions(readOnly: true, singleInstance: false),
    );
    addTearDown(reopened.close);
    final book = await BankTransfer.copy(
      source: reopened,
      target: target,
      bookId: id,
    );
    expect(book, isNot(1));
    await local.close();
    target = await local.database;
    final after = await contents(target);
    for (final entry in before.entries) {
      expect(
        after[entry.key]!.take(entry.value.length),
        entry.value,
        reason: entry.key,
      );
    }
    final nodes = await target.query(
      'nodes',
      where: 'bookId = ?',
      whereArgs: [book],
      orderBy: 'depth',
    );
    final child = nodes.last['id'] as String;
    expect(child, isNot('child'));
    expect(nodes.last['parentId'], nodes.first['id']);
    final ids = {
      for (final q in await target.query(
        'questions',
        where: 'bookId = ?',
        whereArgs: [book],
      ))
        q['content']: q['id'] as int,
    };
    final first = ids['selected-1']!;
    final second = ids['selected-2']!;
    expect(await RoundStorage.orderedIds(target, book), [second, first]);
    final rounds = PracticeRoundRepository(local);
    final active = (await rounds.list(bookId: book, active: true)).single;
    expect(active.scope, ChapterScope(child));
    expect(active.currentIndex, 1);
    final initial = await rounds.read(active.parentRoundId!);
    expect(initial.round.bookId, book);
    expect(initial.answers[first]!.responses, ['first']);
    expect(initial.previous[first]!.responses, ['old']);
    final paper = await rounds.read(active.id);
    expect(paper.questionIds, [second, first]);
    expect(paper.previous[first]!.responses, ['first']);
    expect(paper.answers[first]!.isCorrect, isTrue);
    expect(paper.drafts[second], ['pending']);
    expect(
      (await rounds.history(first)).map((a) => a.answer.responses.single),
      ['correct', 'first', 'old'],
    );
    expect(
      (await UserAnswerRepository(local).getUserAnswer(first))!.bookId,
      book,
    );
    expect(await ReviewRepository(local).getStarredIds(book), {first});

    final sessions = StudySessionRepository(local);
    expect(
      (await sessions.findActive(
        book,
        'Practice',
        nodeId: child,
      ))!.currentIndex,
      1,
    );
    final test = (await sessions.getAllCompletedTests()).singleWhere(
      (t) => t.bookId == book,
    );
    expect(test.nodeId, child);
    expect(test.testPackageHash, 'selected');
    final entries = TestSnapshot.decode(test.answersJson);
    expect(entries.map((e) => e.questionId), [first, second]);
    expect(entries.first.responses, ['old']);
    expect(entries.last.isAnswered, isFalse);
    final archived = (await sessions.getTestQuestions(test.id))[first]!;
    expect(archived.id, first);
    expect(archived.bookId, book);
    expect(archived.nodeId, child);
    expect(archived.parentId, ids['selected-3']);
    expect(archived.parentContent, 'selected passage');
    expect(archived.content, 'archived');
    final chat = (await target.query(
      'ai_chat_sessions',
      where: 'questionId = ?',
      whereArgs: [first],
    )).single;
    expect(chat['lastScrollOffset'], 81);
    final message = (await target.query(
      'ai_chat_history',
      where: 'sessionId = ?',
      whereArgs: [chat['id']],
    )).single;
    expect(message['text'], 'selected reply');
    expect(message['isInterrupted'], 1);
    expect(await target.rawQuery('PRAGMA foreign_key_check'), isEmpty);
  });

  test('remapped reset attempts stay detached after a retry', () async {
    await seed(source, 'source');
    await seed(target, 'local');
    final original = PracticeRoundRepository(AppDatabase.attach(source));
    final round = (await original.mostRecentActive())!;
    await original.reset(round.id, 1);
    await original.saveDraft(round.id, 1, ['retry']);

    final book = await copy();
    final rounds = PracticeRoundRepository(local);
    final active = (await rounds.list(bookId: book, active: true)).single;
    final paper = await rounds.read(active.id);
    final [other, question] = paper.questionIds;
    expect(active.id, isNot(round.id));
    expect(question, isNot(1));
    expect(paper.answers, isEmpty);
    expect(paper.drafts[question], ['retry']);
    expect(paper.drafts[other], ['pending']);
    expect(paper.previous[question]!.responses, ['first']);
    final answers = UserAnswerRepository(local);
    expect((await answers.getUserAnswer(question))!.responses, ['first']);
    expect((await answers.getUserAnswer(1))!.responses, ['correct']);
    expect((await ReviewRepository(local).getCounts())[book]!.mistakes, 1);

    await rounds.submit(
      active.id,
      UserAnswer(
        bookId: book,
        questionId: question,
        responses: ['final'],
        isCorrect: true,
        answeredAt: 12,
      ),
    );
    expect(
      (await rounds.history(question)).map((a) => a.answer.responses.single),
      ['final', 'first', 'old'],
    );
    final raw = await target.query(
      'answer_attempts',
      where: 'roundId = ? AND questionId = ? AND bookId = ?',
      whereArgs: [active.id, question, book],
      orderBy: 'id',
    );
    expect(raw.map((row) => row['response']), ['["correct"]', '["final"]']);
    expect(await RoundStorage.isConsistent(target), isTrue);
  });

  test('replacement removes only matching attached rows, preserving detached tests', () async {
    await seed(source, 'same');
    await seed(target, 'same');
    await target.update('books', {'name': 'destination'});
    final archive = await target.insert(
      'study_sessions',
      const StudySession(
        bookId: null,
        mode: 'Test',
        startTime: 5,
        lastActiveTime: 6,
        isCompleted: true,
        isActive: false,
        testPackageHash: 'same',
      ).toMap(),
    );
    final before = await contents(target);
    await expectLater(copy(), throwsStateError);
    expect(await contents(target), before);
    await source.update('books', {'name': 'replacement'});
    final id = await copy(replace: true);
    expect(id, isNot(1));
    expect((await target.query('books')).single['name'], 'replacement');
    final tests = await StudySessionRepository(local).getAllCompletedTests();
    expect(tests, hasLength(2));
    expect(tests.singleWhere((t) => t.id == archive).bookId, isNull);
    expect(tests.singleWhere((t) => t.id != archive).bookId, id);
    expect(await target.query('ai_chat_history'), hasLength(1));
    expect(await target.query('practice_rounds'), hasLength(2));
  });

  test(
    'unavailable legacy test question never addresses an unrelated question',
    () async {
      await seed(source, 'selected');
      await seed(target, 'local');
      await target.insert('questions', {
        'id': 99,
        'bookId': 1,
        'questionType': 'fill_blank',
      });
      await source.insert(
        'study_sessions',
        StudySession(
          bookId: 1,
          mode: 'Test',
          startTime: 5,
          lastActiveTime: 6,
          isCompleted: true,
          isActive: false,
          totalQuestions: 1,
          answersJson: TestSnapshot.encodeIds([99], {}),
        ).toMap(),
      );
      final id = await copy();
      final missing =
          (await StudySessionRepository(local).getAllCompletedTests())
              .singleWhere((s) => s.bookId == id && s.totalQuestions == 1);
      final entry = TestSnapshot.decode(missing.answersJson).single;
      expect(entry.questionId, lessThan(0));
      expect(
        await target.query(
          'questions',
          where: 'id = ?',
          whereArgs: [entry.questionId],
        ),
        isEmpty,
      );
    },
  );

  test(
    'a bad archive reference rolls back even after replacement started',
    () async {
      await seed(source, 'same');
      await seed(target, 'same');
      final before = await contents(target);
      final row = (await source.query('test_questions')).first;
      final payload =
          jsonDecode(row['payload'] as String) as Map<String, dynamic>;
      payload['bookId'] = 8;
      await source.update(
        'test_questions',
        {'payload': jsonEncode(payload)},
        where: 'questionId = ?',
        whereArgs: [row['questionId']],
      );
      await expectLater(copy(replace: true), throwsStateError);
      expect(await contents(target), before);
    },
  );

  test('copy refuses crossed attempt pointers and cyclic content', () async {
    await seed(source, 'source');
    await seed(target, 'other');
    final before = await contents(target);
    await source.update('practice_round_items', {
      'previousAttemptId': 1,
    }, where: 'questionId = 2');
    await expectLater(copy(), throwsStateError);
    await source.update('practice_round_items', {
      'previousAttemptId': null,
    }, where: 'questionId = 2');
    await source.update('nodes', {'parentId': 'child'}, where: "id = 'root'");
    await expectLater(copy(), throwsStateError);
    expect(await contents(target), before);
  });

  test(
    'active exam resumes on its original question and keeps the timer',
    () async {
      await seed(source, 'selected');
      await seed(target, 'other');
      await source.update('study_sessions', {
        'isActive': 1,
        'isCompleted': 0,
      }, where: "mode = 'Test'");
      final id = await copy();
      final draft = (await StudySessionRepository(
        local,
      ).getActiveTests()).single.session;
      final attempt = await TestAttempt.resume(
        local,
        bookId: id,
        nodeId: draft.nodeId,
        sessionId: draft.id,
      );
      expect(attempt.questions.map((q) => q.content), [
        'archived',
        'unanswered',
      ]);
      expect(attempt.answers[attempt.questions.first.id]!.responses, ['old']);
      expect(attempt.index, 1);
      expect(attempt.elapsedSeconds, 32);
      final before = await contents(target);
      await source.delete('test_questions', where: 'questionId = 1');
      await expectLater(copy(replace: true), throwsStateError);
      expect(await contents(target), before);
    },
  );

  test('page boundaries keep all questions, parent links and stars', () async {
    await seed(source, 'selected');
    final batch = source.batch();
    for (var i = 4; i <= 1030; i++) {
      batch.insert('questions', {
        'id': i,
        'bookId': 1,
        'parentId': 3,
        'questionType': 'fill_blank',
      });
      batch.insert('starred_questions', {
        'bookId': 1,
        'questionId': i,
        'starredAt': i,
      });
    }
    await batch.commit(noResult: true);
    await copy();
    expect(
      (await target.query('questions', where: 'parentId IS NOT NULL')).length,
      1028,
    );
    expect((await target.query('starred_questions')).length, 1028);
  });
}
