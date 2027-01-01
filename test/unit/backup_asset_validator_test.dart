import 'dart:io';

import 'package:archive/archive.dart';
import 'package:ezp/ezp.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/data/database/app_database.dart';
import 'package:gotit/data/models/question.dart';
import 'package:gotit/data/models/study_session.dart';
import 'package:gotit/data/repositories/book_repository.dart';
import 'package:gotit/data/repositories/question_repository.dart';
import 'package:gotit/data/repositories/study_session_repository.dart';
import 'package:gotit/domain/services/backup_asset_validator.dart';
import 'package:gotit/domain/services/backup_service.dart';
import 'package:gotit/domain/services/package_service.dart';
import 'package:gotit/platform/app_paths.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  late Directory root;
  late DirectoryAppPaths paths;
  late AppDatabase app;
  late Database db;
  late BackupService service;
  late Directory assets;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('gotit-backup-asset-');
    addTearDown(() => root.delete(recursive: true));
    paths = DirectoryAppPaths(root);
    app = AppDatabase(
      factory: databaseFactoryFfi,
      path: await paths.databaseFile(),
    );
    addTearDown(app.close);
    db = await app.database;
    service = await BackupService.create(
      paths: paths,
      database: app,
      appVersion: 'test',
    );
    assets = service.packagesRoot;
  });

  final missing = throwsA(isA<BackupAssetException>());
  final failure = throwsA(
    isA<BackupException>().having(
      (error) => error.kind,
      'kind',
      BackupFailure.missingAssets,
    ),
  );

  for (final single in [false, true]) {
    test(
      '${single ? 'bank' : 'library'} backup rejects a diagram lost during export or restore',
      () async {
        final packages = PackageService(paths: paths, database: app);
        final imported = await packages.importFile(
          File('assets/demo_packages/demo-comprehensive.ezp'),
        );
        expect(imported.isSuccess, isTrue, reason: imported.errorMessage);
        final bank = (await BookRepository(app).getBookById(imported.bookId!))!;
        final bookId = single ? bank.id : null;
        const diagram = 'images/geometry_diagram.png';
        final entry = 'packages/${bank.contentHash}/$diagram';
        final image = File(p.join(assets.path, bank.contentHash, diagram));
        final backup = File(p.join(root.path, 'library.gotitbackup'));
        await service.exportTo(backup, bookId: bookId);
        final good = await backup.readAsBytes();
        final zip = ZipDecoder().decodeBytes(good, verify: true);
        final file = zip.find(entry)!;
        expect(file.size, isPositive);

        // Losing one asset after the snapshot must not replace a good export.
        await expectLater(
          service.exportTo(
            backup,
            bookId: bookId,
            onProgress: (phase, _) {
              if (phase == BackupPhase.packingArchive) image.deleteSync();
            },
          ),
          failure,
        );
        expect(await backup.readAsBytes(), good);
        expect(await image.exists(), isFalse);

        // A valid live copy must not mask incomplete staged data.
        await image.writeAsBytes(file.content);
        await db.update('books', {'name': 'Keep'});
        zip.removeFile(file);
        await backup.writeAsBytes(ZipEncoder().encode(zip));
        var prompted = false;
        await expectLater(
          service.restoreFrom(
            backup,
            confirmLibrary: () async => prompted = true,
            confirmBank: (_, _) async => prompted = true,
          ),
          failure,
        );
        expect(prompted, isFalse);
        expect(db.isOpen, isTrue);
        expect((await db.query('books')).single['name'], 'Keep');
        expect(await image.length(), isPositive);

        await image.writeAsBytes([]);
        await expectLater(service.exportTo(backup, bookId: bookId), failure);
        await backup.writeAsBytes(good);
        await service.restoreFrom(backup, confirmBank: (_, _) async => true);
        expect(await image.readAsBytes(), file.content);
      },
    );
  }

  group('Markdown assets', () {
    const image = '![diagram](images/figure.png)';
    const entry = 'packages/bank/images/figure.png';
    Future<void> validate() => BackupAssetValidator.validate(db, assets);

    setUp(() async {
      await db.insert('books', {
        'id': 1,
        'contentHash': 'bank',
        'sourceName': 'bank.ezp',
        'totalQuestions': 1,
        'createdAt': 1,
        'updatedAt': 1,
      });
    });

    test('text, URLs, code, math and chat need no package directory', () async {
      const question = Question(
        bookId: 1,
        content: r'''
![remote](https://example.invalid/a.jpg)
![remote](http://example.invalid/b.svg)
![blocked](file:///image.png)
![outside](../image.png)
[link](images/page.html)
\![escaped](images/not-an-image.png)
`![inline example](images/a.png)`
$![formula](images/b.png)$

```
![fenced example](images/c.png)
```
''',
      );
      final id = await db.insert('questions', question.toMap());
      final chat = await db.insert('ai_chat_sessions', {
        'questionId': id,
        'createdAt': 1,
      });
      await db.insert('ai_chat_history', {
        'sessionId': chat,
        'text': image,
        'isUser': 1,
        'timestamp': 1,
      });
      expect(await assets.exists(), isFalse);
      await validate();
      await BackupAssetValidator.validatePacked(db, {});
      final file = File(p.join(root.path, 'no-assets.gotitbackup'));
      await service.exportTo(file, bookId: 1);
      await service.restoreFrom(file, confirmBank: (_, _) async => true);
      expect(await (await app.database).query('ai_chat_history'), hasLength(1));
    });

    const fields = {
      'passage': Question(
        bookId: 1,
        questionType: QuestionType.passage,
        content: image,
      ),
      'choice': Question(
        bookId: 1,
        choices: [QuestionChoice(key: 'A', content: image)],
      ),
      'judgement explanation': Question(
        bookId: 1,
        questionType: QuestionType.trueFalse,
        explanation: image,
      ),
      'cloze': Question(
        bookId: 1,
        questionType: QuestionType.cloze,
        content: '$image {{answer}}',
      ),
      'fill blank': Question(
        bookId: 1,
        questionType: QuestionType.fillBlank,
        content: image,
      ),
      'card front': Question(
        bookId: 1,
        questionType: QuestionType.flashcard,
        front: image,
      ),
      'card back': Question(
        bookId: 1,
        questionType: QuestionType.flashcard,
        back: image,
      ),
      'legacy card': Question(
        bookId: 1,
        questionType: QuestionType.flashcard,
        answer: [image],
      ),
    };
    for (final field in fields.entries) {
      test('checks ${field.key}', () async {
        await db.insert('questions', field.value.toMap());
        await expectLater(validate(), missing);
        await expectLater(
          BackupAssetValidator.validatePacked(db, {entry: 0}),
          missing,
        );
        await BackupAssetValidator.validatePacked(db, {entry: 42});
      });
    }

    test(
      'resolves reference links, titles, Unicode and dimensions across pages',
      () async {
        final batch = db.batch();
        for (var i = 0; i < 150; i++) {
          batch.insert(
            'questions',
            Question(bookId: 1, content: 'Text $i').toMap(),
          );
        }
        await batch.commit(noResult: true);
        const question = Question(
          bookId: 1,
          content: '''
![Plot][plot]

[plot]: <./figures/图%20(1).svg?v=1#40x30> "A figure"
''',
        );
        await db.insert('questions', question.toMap());
        await expectLater(validate(), missing);
        final file = File(p.join(assets.path, 'bank', 'figures', '图 (1).svg'));
        await file.create(recursive: true);
        await expectLater(validate(), missing);
        await file.writeAsString('<svg xmlns="http://www.w3.org/2000/svg"/>');
        await validate();
        await BackupAssetValidator.validatePacked(db, {
          'packages/bank/figures/图 (1).svg': 42,
        });
      },
    );

    test('a frozen passage still owns images after bank deletion', () async {
      final parent = await db.insert('questions', fields['passage']!.toMap());
      await db.insert(
        'questions',
        Question(
          bookId: 1,
          parentId: parent,
          content: 'Read the passage',
        ).toMap(),
      );
      final paper = await QuestionRepository(app).getAnswerableQuestions(1);
      expect(paper.single.displayPassage, image);
      final sessions = StudySessionRepository(app);
      final sessionId = await sessions.saveSession(
        const StudySession(
          bookId: 1,
          mode: 'Test',
          startTime: 1,
          lastActiveTime: 1,
          totalQuestions: 1,
        ),
        paper: paper,
      );
      await sessions.saveTestSnapshot(
        sessionId: sessionId,
        bookId: 1,
        answers: {},
        currentIndex: 0,
        elapsedSeconds: 1,
        submit: true,
      );
      await db.delete('books');
      expect(await db.query('questions'), isEmpty);
      await expectLater(validate(), missing);
      await expectLater(
        BackupAssetValidator.validatePacked(db, {
          'packages/other/images/figure.png': 1,
        }),
        missing,
      );
      final file = File(p.join(root.path, 'archive.gotitbackup'));
      await expectLater(service.exportTo(file), failure);
      final graphic = File(p.join(root.path, entry));
      await graphic.create(recursive: true);
      await graphic.writeAsString('diagram');
      await validate();
      await service.exportTo(file);
      await graphic.delete();
      await service.restoreFrom(file);
      expect(await graphic.readAsString(), 'diagram');
    });
  });
}
