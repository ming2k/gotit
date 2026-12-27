import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/data/models/practice_scope.dart';
import 'package:gotit/data/repositories/question_repository.dart';
import 'package:gotit/data/repositories/study_session_repository.dart';
import 'package:gotit/domain/services/package_service.dart';
import 'package:gotit/platform/app_paths.dart';
import 'package:gotit/ui/screens/practice/practice_session_controller.dart';

import '../support/app_harness.dart';
import '../support/sqlite.dart';

void main() {
  setUpAll(useFfiSqlite);
  final harness = AppHarness();
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  for (final size in [1000, 10000]) {
    test('practice and sample a bank with $size distinct passages', () async {
      await harness.seedChemistryBook();
      final db = harness.db;
      await db.delete('questions');
      await db.update('books', {'totalQuestions': size});
      // One child per passage exercises both parameter lists beyond 999.
      await db.execute('''
        WITH RECURSIVE seq(n) AS (
          SELECT 1 UNION ALL SELECT n + 1 FROM seq WHERE n < $size
        )
        INSERT INTO questions (id, bookId, nodeId, sortOrder, questionType, content, choices, answer)
        SELECT n, 1, 'n1', n, 'passage', 'Passage ' || n, '[]', '[]' FROM seq
      ''');
      await db.execute('''
        INSERT INTO questions (id, bookId, nodeId, parentId, sortOrder, questionType, content, choices, answer)
        SELECT id + $size, 1, 'n1', id, id, 'fill_blank', 'Question ' || id, '[]', '["A"]' FROM questions
      ''');
      final questions = QuestionRepository(harness.appDb);
      final session = PracticeSessionController(
        bookId: 1,
        mode: StudySessionRepository.modePractice,
        database: harness.appDb,
        packages: PackageService(
          paths: DirectoryAppPaths(harness.tmp),
          database: harness.appDb,
        ),
      );
      addTearDown(session.dispose);
      final baseline = ProcessInfo.currentRss;
      final timer = Stopwatch()..start();
      await session.load(const BookScope());
      final open = timer.elapsedMilliseconds;
      final rss = ProcessInfo.currentRss - baseline;
      expect(session.questions, hasLength(size));
      expect(session.current.parentContent, 'Passage 1');
      timer.reset();
      for (var i = 1; i <= 100; i++) {
        await session.changePage((size - 1) * i ~/ 100);
      }
      final navigation = timer.elapsedMicroseconds ~/ 100;
      expect(session.current.parentContent, 'Passage $size');
      timer.reset();
      final paper = await questions.drawTestPaper(1, count: 20);
      final sample = timer.elapsedMicroseconds;
      expect(paper, hasLength(20));
      expect(paper.every((q) => q.parentContent != null), isTrue);
      final ids = [for (var i = size; i > 0; i--) i + size, size + 1];
      final selected = await questions.getQuestionsByIds(ids);
      expect(selected, hasLength(size));
      expect(selected.first.parentContent, 'Passage 1');
      expect(selected.last.parentContent, 'Passage $size');
      // Diagnostic observations only. Host RSS includes the Flutter tester,
      // FFI and allocator effects. Do not gate CI on wall time or memory.
      // ignore: avoid_print
      print(
        'bank=$size open=${open}ms rssDelta=$rss bytes '
        'pageWithSave=${navigation}us draw20=${sample}us',
      );
    });
  }
}
