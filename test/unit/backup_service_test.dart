import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/data/database/app_database.dart';
import 'package:gotit/data/models/backup_manifest.dart';
import 'package:gotit/data/models/practice_scope.dart';
import 'package:gotit/data/models/study_session.dart';
import 'package:gotit/data/models/user_answer.dart';
import 'package:gotit/data/repositories/practice_round_repository.dart';
import 'package:gotit/data/repositories/question_repository.dart';
import 'package:gotit/data/repositories/review_repository.dart';
import 'package:gotit/data/repositories/study_session_repository.dart';
import 'package:gotit/data/repositories/user_answer_repository.dart';
import 'package:gotit/domain/services/package_service.dart';
import 'package:gotit/platform/app_paths.dart';
import 'package:gotit/domain/services/backup_service.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../fixtures/schema_v1.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  test(
    'exports and restores a database snapshot with package assets',
    () async {
      final fixture = await _BackupFixture.create();
      addTearDown(fixture.dispose);

      final backup = File(p.join(fixture.root.path, 'library.gotitbackup'));
      final exported = await fixture.service.exportTo(backup);

      expect(await backup.exists(), isTrue);
      expect(exported.manifest.isSingleBank, isFalse);
      expect(exported.manifest.bookCount, 1);
      expect(exported.manifest.questionCount, 1);

      await fixture.liveDb.delete('books');
      expect(await _bookCount(fixture.liveDb), 0);

      final restored = await fixture.service.restoreFrom(backup);
      expect(restored.manifest.bookCount, 1);
      expect(await _bookCount(fixture.liveDb), 1);
      expect(await _questionCount(fixture.liveDb), 1);

      final asset = File(
        p.join(fixture.packagesRoot.path, 'hash-1', 'images', 'diagram.png'),
      );
      expect(await asset.exists(), isTrue);
      expect(await asset.readAsString(), 'image-bytes');
    },
  );

  group('single-bank backups', () {
    late _BackupFixture fixture;
    late File backup;

    setUp(() async {
      fixture = await _BackupFixture.create();
      addTearDown(fixture.dispose);
      await fixture.addBank(2);
      backup = File(p.join(fixture.root.path, 'bank.gotitbackup'));
    });

    Future<void> expectRejectedBeforeConfirmation() async {
      var prompted = false;
      final original = fixture.liveDb;
      await expectLater(
        fixture.service.restoreFrom(
          backup,
          confirmBank: (_, _) async {
            prompted = true;
            return true;
          },
        ),
        throwsA(_failure(BackupFailure.invalidArchive)),
      );
      expect(prompted, isFalse);
      expect(original.isOpen, isTrue);
      expect(await _bookCount(original), 2);
      expect(await fixture.asset.readAsString(), 'image-bytes');
    }

    test(
      'only the chosen bank, its chat, test and package leave the library',
      () async {
        await fixture.addBank(3);
        for (final id in [1, 2, 3]) {
          await fixture.addHistory(id);
        }
        // Deleting a bank leaves its completed test and package archived.
        await fixture.liveDb.delete('books', where: 'id = 3');
        final exported = await fixture.service.exportTo(backup, bookId: 2);
        final archive = ZipDecoder().decodeBytes(await backup.readAsBytes());
        expect(
          archive.files.map((entry) => entry.name),
          unorderedEquals([
            'manifest.json',
            'quiz.db',
            'packages/hash-2/images/diagram.png',
          ]),
        );
        final metadata = jsonDecode(
          utf8.decode(archive.find('manifest.json')!.content),
        );
        expect(metadata['format'], isNot(BackupManifest.formatName));
        final manifest = BackupManifest.fromJson(metadata);
        expect(manifest.toJson(), exported.manifest.toJson());
        expect(manifest.isSingleBank, isTrue);
        expect(manifest.bookCount, 1);
        expect(manifest.questionCount, 1);

        final bytes = archive.find('quiz.db')!.content;
        expect(sha256.convert(bytes).toString(), manifest.databaseSha256);
        // A deleted row can still be readable on SQLite free pages.
        final raw = latin1.decode(bytes);
        expect(raw, isNot(contains('private chat 1')));
        expect(raw, isNot(contains('Question 3')));
        final file = File(p.join(fixture.root.path, 'export.db'));
        await file.writeAsBytes(bytes);
        final snapshot = await databaseFactoryFfi.openDatabase(
          file.path,
          options: OpenDatabaseOptions(readOnly: true, singleInstance: false),
        );
        addTearDown(snapshot.close);
        expect(await snapshot.rawQuery('PRAGMA foreign_key_check'), isEmpty);
        expect(
          (await snapshot.rawQuery('PRAGMA integrity_check'))
              .single
              .values
              .single,
          'ok',
        );
        expect((await snapshot.query('books')).single['contentHash'], 'hash-2');
        expect(
          (await snapshot.query('questions')).single['content'],
          'Question 2',
        );
        expect(
          (await snapshot.query('ai_chat_history')).single['text'],
          'private chat 2',
        );
        expect(
          (await snapshot.query('study_sessions')).single['testPackageHash'],
          'hash-2',
        );
        expect(
          (await snapshot.query('test_questions')).single['payload'],
          contains('Question 2'),
        );
        expect(await _bookCount(fixture.liveDb), 2);
        expect(await fixture.liveDb.query('ai_chat_history'), hasLength(2));
        expect(await fixture.liveDb.query('test_questions'), hasLength(3));
        expect(await fixture.assetFor(3).readAsString(), 'image 3');
      },
    );

    test(
      'import retains other banks and archived tests even if names match',
      () async {
        await fixture.addHistory(2);
        await fixture.addRetry(2);
        await fixture.service.exportTo(backup, bookId: 2);

        final target = await _BackupFixture.create();
        addTearDown(target.dispose);
        await target.liveDb.update('books', {'name': 'Bank 2'});
        await target.addHistory(1);
        await target.addBank(3);
        await target.addHistory(3);
        await target.liveDb.delete('books', where: 'id = 3');
        await target.asset.writeAsString('local image');
        await expectLater(
          target.service.restoreFrom(backup),
          throwsA(_failure(BackupFailure.cancelled)),
        );
        expect(await _bookCount(target.liveDb), 1);
        expect(await target.assetFor(2).exists(), isFalse);
        final prompts = <(String, bool)>[];
        final result = await target.service.restoreFrom(
          backup,
          confirmBank: (name, exists) async {
            prompts.add((name, exists));
            return true;
          },
          confirmLibrary: () async => fail('Not a full restore'),
        );
        expect(prompts, [('Bank 2', false)]);
        expect(result.manifest.isSingleBank, isTrue);
        final db = target.liveDb;
        expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
        expect(await _bookCount(db), 2);
        expect(await _questionCount(db), 2);
        final chats = await db.query('ai_chat_history');
        expect(
          chats.map((r) => r['text']),
          unorderedEquals(['private chat 1', 'private chat 2']),
        );
        final sessions = await db.query('study_sessions');
        expect(
          sessions.map((r) => r['testPackageHash']),
          unorderedEquals(['hash-1', 'hash-2', 'hash-3']),
        );
        expect(await db.query('test_questions'), hasLength(3));
        expect(await target.asset.readAsString(), 'local image');
        expect(await target.assetFor(2).readAsString(), 'image 2');
        expect(await target.assetFor(3).readAsString(), 'image 3');

        final restored = PracticeRoundRepository(AppDatabase.attach(db));
        final active = (await restored.list(active: true)).single;
        final paper = await restored.read(active.id);
        final id = paper.questionIds.single;
        expect(paper.previous[id]!.responses, ['B']);
        expect(paper.drafts[id], ['pending']);
        expect((await restored.history(id)).single.round!.isCompleted, isTrue);
      },
    );

    test(
      'a matching hash requires explicit consent before replacement',
      () async {
        await fixture.addHistory(1);
        await fixture.service.exportTo(backup, bookId: 2);
        await fixture.addHistory(2);
        final retryId = await fixture.addRetry(2);
        final original = fixture.liveDb;
        final rounds = PracticeRoundRepository(AppDatabase.attach(original));
        await original.update('books', {'name': 'Renamed'}, where: 'id = 2');
        await original.update('questions', {
          'content': 'Edited',
        }, where: 'bookId = 2');
        await fixture.assetFor(2).writeAsString('local image');
        await fixture.asset.writeAsString('keep');
        final prompts = <(String, bool)>[];
        for (final consent in [null, false, true]) {
          final restore = fixture.service.restoreFrom(
            backup,
            confirmBank: consent == null
                ? null
                : (name, exists) async {
                    prompts.add((name, exists));
                    return consent;
                  },
          );
          if (consent == true) {
            await restore;
            break;
          }
          await expectLater(
            restore,
            throwsA(_failure(BackupFailure.cancelled)),
          );
          expect(original.isOpen, isTrue);
          expect(await _bookCount(original), 2);
          expect(await original.query('ai_chat_history'), hasLength(2));
          expect(await original.query('test_questions'), hasLength(2));
          expect((await rounds.read(retryId)).drafts[2], ['pending']);
          expect(
            (await original.query(
              'questions',
              where: 'bookId = 2',
            )).single['content'],
            'Edited',
          );
          expect(await fixture.assetFor(2).readAsString(), 'local image');
          expect(await fixture.marker.exists(), isFalse);
        }
        expect(prompts, [('Renamed', true), ('Renamed', true)]);
        final db = fixture.liveDb;
        expect(await _bookCount(db), 2);
        expect(
          (await db.query(
            'books',
            where: "contentHash = 'hash-2'",
          )).single['name'],
          'Bank 2',
        );
        expect(
          (await db.query('questions')).map((r) => r['content']),
          unorderedEquals(['Question', 'Question 2']),
        );
        expect(
          (await db.query('ai_chat_history')).single['text'],
          'private chat 1',
        );
        expect(
          (await db.query('study_sessions')).single['testPackageHash'],
          'hash-1',
        );
        expect(await db.query('test_questions'), hasLength(1));
        expect(await db.query('practice_rounds'), isEmpty);
        expect(await fixture.asset.readAsString(), 'keep');
        expect(await fixture.assetFor(2).readAsString(), 'image 2');
      },
    );

    test(
      'a full database labelled as one bank fails before confirmation',
      () async {
        final exported = await fixture.service.exportTo(backup);
        final archive = ZipDecoder().decodeBytes(await backup.readAsBytes());
        final manifest = BackupManifest.fromJson({
          ...exported.manifest.toJson(),
          'format': BackupManifest.bankFormatName,
          'bookCount': 1,
        });
        await _writeArchive(backup, manifest, archive.find('quiz.db')!.content);
        await expectRejectedBeforeConfirmation();
      },
    );

    for (final count in [0, 2]) {
      test(
        'incomplete bank with $count answerable items cannot replace local work',
        () async {
          final source = await _BackupFixture.create();
          addTearDown(source.dispose);
          if (count == 0) {
            await source.liveDb.delete('questions');
          } else {
            await source.liveDb.insert('questions', {
              'bookId': 1,
              'content': 'Second',
              'questionType': 'fill_blank',
            });
          }
          await expectLater(
            source.service.exportTo(backup, bookId: 1),
            throwsA(_failure(BackupFailure.inconsistentLibrary)),
          );
          expect(await backup.exists(), isFalse);
          await _writeUncheckedSnapshot(source, backup, single: true);
          await expectRejectedBeforeConfirmation();
        },
      );
    }

    test('a second package fails before confirmation', () async {
      await fixture.service.exportTo(backup, bookId: 2);
      final archive = ZipDecoder().decodeBytes(await backup.readAsBytes());
      archive.add(
        ArchiveFile.string(
          'packages/hash-1/images/diagram.png',
          'unexpected image',
        ),
      );
      await backup.writeAsBytes(ZipEncoder().encode(archive));
      await expectRejectedBeforeConfirmation();
    });

    test(
      '2,075 questions retain their order and progress through transfer',
      () async {
        const size = 2075;
        final db = fixture.liveDb;
        final batch = db.batch();
        for (var i = 1; i < size; i++) {
          batch.insert('questions', {
            'bookId': 1,
            'content': 'Question number ${i + 1}',
            'questionType': 'fill_blank',
            'answer': '["answer"]',
            'sortOrder': i,
          });
        }
        batch.update('books', {'totalQuestions': size}, where: 'id = 1');
        await batch.commit(noResult: true);
        final repo = PracticeRoundRepository(AppDatabase.attach(db));
        final round = (await repo.open(1, const BookScope()))!;
        expect(round.questionIds, hasLength(size));
        await repo.submit(
          round.round.id,
          UserAnswer(
            bookId: 1,
            questionId: round.questionIds[504],
            responses: ['answer'],
            isCorrect: true,
            answeredAt: 100,
          ),
        );
        await repo.saveDraft(round.round.id, round.questionIds[505], [
          'partial',
        ]);
        await repo.savePosition(round.round.id, 505);
        final result = await fixture.service.exportTo(backup, bookId: 1);
        expect(result.manifest.questionCount, size);
        await repo.clearBookRecords(1);
        await fixture.service.restoreFrom(
          backup,
          confirmBank: (_, exists) async => exists,
        );
        final restored = PracticeRoundRepository(
          AppDatabase.attach(fixture.liveDb),
        );
        final active = (await restored.mostRecentActive())!;
        final paper = await restored.read(active.id);
        expect(active.currentIndex, 505);
        expect(paper.questionIds, hasLength(size));
        expect(paper.answers[paper.questionIds[504]]?.isCorrect, true);
        expect(paper.drafts[paper.questionIds[505]], ['partial']);
        final rows = await fixture.liveDb.query(
          'questions',
          columns: ['content'],
          where: 'id = ?',
          whereArgs: [paper.questionIds[505]],
        );
        expect(rows.single['content'], 'Question number 506');
        expect(await _bookCount(fixture.liveDb), 2);
      },
    );

    test(
      'a failed reopen rolls back the replacement and keeps other banks',
      () async {
        await fixture.service.exportTo(backup, bookId: 2);
        var attempts = 0;
        final target = await _BackupFixture.create(
          beforeReopen: () async {
            if (++attempts == 1) throw StateError('simulated reopen failure');
          },
        );
        addTearDown(target.dispose);
        await target.addBank(2);
        await target.addHistory(1);
        await target.addHistory(2);
        await target.assetFor(2).writeAsString('local image');
        await expectLater(
          target.service.restoreFrom(backup, confirmBank: (_, _) async => true),
          throwsA(_failure(BackupFailure.installFailed)),
        );
        expect(attempts, 2);
        expect(await _bookCount(target.liveDb), 2);
        expect(await target.liveDb.query('ai_chat_history'), hasLength(2));
        expect(await target.liveDb.query('test_questions'), hasLength(2));
        expect(await target.asset.readAsString(), 'image-bytes');
        expect(await target.assetFor(2).readAsString(), 'local image');
        expect(await target.marker.exists(), isFalse);
      },
    );
  });

  test(
    'a full restore retains reset attempts without reactivating them',
    () async {
      final fixture = await _BackupFixture.create();
      addTearDown(fixture.dispose);
      final backup = File(p.join(fixture.root.path, 'rounds.gotitbackup'));
      final repo = PracticeRoundRepository(AppDatabase.attach(fixture.liveDb));
      final retryId = await fixture.addRetry(1);
      await repo.submit(
        retryId,
        const UserAnswer(
          bookId: 1,
          questionId: 1,
          responses: ['A'],
          isCorrect: true,
          answeredAt: 20,
        ),
      );
      await repo.reset(retryId, 1);
      await repo.saveDraft(retryId, 1, ['new draft']);
      final attempts = await fixture.liveDb.query(
        'answer_attempts',
        orderBy: 'id',
      );
      expect(attempts, hasLength(2));
      await fixture.service.exportTo(backup);
      await repo.clearBookRecords(1);
      expect(await repo.list(), isEmpty);
      await fixture.service.restoreFrom(backup);
      expect(
        await fixture.liveDb.query('answer_attempts', orderBy: 'id'),
        attempts,
      );
      final app = AppDatabase.attach(fixture.liveDb);
      final restored = PracticeRoundRepository(app);
      final paper = await restored.read(retryId);
      expect(paper.previous[1]!.responses, ['B']);
      expect(paper.drafts[1], ['new draft']);
      expect(paper.answers, isEmpty);
      expect((await restored.mostRecentActive())!.id, retryId);
      expect((await restored.history(1)).single.round!.isCompleted, isTrue);
      expect((await ReviewRepository(app).getCounts())[1]!.mistakes, 1);
      expect(
        (await UserAnswerRepository(app).getLatestAnswers(1))[1]!.responses,
        ['B'],
      );
    },
  );

  for (final single in [false, true]) {
    test(
      'upgrades reset answers in a v5 ${single ? 'bank' : 'library'} backup',
      () async {
        final fixture = await _BackupFixture.create();
        addTearDown(fixture.dispose);
        final path = p.join(fixture.root.path, 'v5.db');
        final db = await databaseFactoryFfi.openDatabase(
          path,
          options: OpenDatabaseOptions(
            version: 5,
            onCreate: (db, version) async {
              await createSchemaV1(db);
              await AppDatabase.migrator.migrate(db, 1, version);
            },
          ),
        );
        try {
          // Reproduce the v5 reset write, including its stale progress cache
          // and comparison pointer, independently of the current repository.
          await db.execute('''
            INSERT INTO books
              (id, contentHash, sourceName, totalQuestions, createdAt, updatedAt)
            VALUES (7, 'hash-v5', 'v5.ezp', 1, 1, 1)
          ''');
          await db.execute('''
            INSERT INTO questions (id, bookId, questionType)
            VALUES (70, 7, 'fill_blank')
          ''');
          await db.execute('''
            INSERT INTO practice_rounds
              (id, bookId, scopeType, number, status, startedAt, lastActiveAt,
               endedAt, totalQuestions)
            VALUES (10, 7, 'book', 1, 'completed', 1, 2, 2, 1),
                   (20, 7, 'book', 2, 'active', 3, 5, NULL, 1)
          ''');
          await db.execute('''
            INSERT INTO answer_attempts
              (id, roundId, bookId, questionId, response, isCorrect, answeredAt)
            VALUES (11, 10, 7, 70, '["prior"]', 1, 2),
                   (21, 20, 7, 70, '["reset"]', 0, 4)
          ''');
          await db.execute('''
            INSERT INTO practice_round_items
              (roundId, questionId, position, attemptId, previousAttemptId, draft)
            VALUES (10, 70, 0, 11, NULL, NULL), (20, 70, 0, NULL, 21, '["resume"]')
          ''');
          await db.execute('''
            INSERT INTO user_answers
              (bookId, questionId, response, isCorrect, answeredAt)
            VALUES (7, 70, '["reset"]', 0, 4)
          ''');
        } finally {
          await db.close();
        }
        final bytes = await File(path).readAsBytes();
        final backup = File(p.join(fixture.root.path, 'v5.gotitbackup'));
        await _writeArchive(
          backup,
          BackupManifest(
            isSingleBank: single,
            schemaVersion: 5,
            appVersion: 'test',
            createdAt: 5,
            databaseSha256: sha256.convert(bytes).toString(),
            bookCount: 1,
            questionCount: 1,
          ),
          bytes,
        );
        final published = await backup.readAsBytes();
        await fixture.service.restoreFrom(
          backup,
          confirmBank: (_, _) async => true,
        );
        expect(await backup.readAsBytes(), published);
        final live = fixture.liveDb;
        expect(await live.getVersion(), AppDatabase.schemaVersion);
        expect(await _bookCount(live), single ? 2 : 1);
        expect(await live.rawQuery('PRAGMA foreign_key_check'), isEmpty);
        final app = AppDatabase.attach(live);
        final rounds = PracticeRoundRepository(app);
        final active = (await rounds.mostRecentActive())!;
        final paper = await rounds.read(active.id);
        final question = paper.questionIds.single;
        expect(paper.answers, isEmpty);
        expect(paper.drafts[question], ['resume']);
        expect(paper.previous[question]!.responses, ['prior']);
        expect((await rounds.history(question)).single.answer.responses, [
          'prior',
        ]);
        expect(
          (await UserAnswerRepository(app).getUserAnswer(question))!.responses,
          ['prior'],
        );
        expect(
          (await ReviewRepository(app).getCounts())[active.bookId]!.everWrong,
          0,
        );
        final raw = await live.query('answer_attempts', orderBy: 'id');
        expect(raw.map((row) => row['response']), ['["prior"]', '["reset"]']);
        expect(raw.last['roundId'], active.id);
        expect(raw.last['questionId'], question);
        expect(raw.last['isCorrect'], 0);
        expect(raw.last['answeredAt'], 4);
      },
    );
  }

  test('an invalid comparison cannot replace a resumable library', () async {
    final fixture = await _BackupFixture.create();
    addTearDown(fixture.dispose);
    final backup = File(p.join(fixture.root.path, 'comparison.gotitbackup'));
    final repo = PracticeRoundRepository(AppDatabase.attach(fixture.liveDb));
    final retry = await fixture.addRetry(1);
    final original = fixture.liveDb;
    final answer = (await original.query('answer_attempts')).single;
    final first = answer['roundId'] as int;
    // Both references pass SQLite's foreign-key checks. A current archive
    // must never compare an item with itself or a retracted answer.
    for (final round in [first, retry]) {
      if (round == retry) await repo.reset(first, 1);
      await original.update(
        'practice_round_items',
        {'previousAttemptId': answer['id']},
        where: 'roundId = ?',
        whereArgs: [round],
      );
      await _writeUncheckedSnapshot(fixture, backup);
      await original.update(
        'practice_round_items',
        {'previousAttemptId': null},
        where: 'roundId = ?',
        whereArgs: [round],
      );
      await expectLater(
        fixture.service.restoreFrom(backup),
        throwsA(_failure(BackupFailure.invalidArchive)),
      );
      expect(original.isOpen, isTrue);
      expect((await repo.read(retry)).drafts[1], ['pending']);
    }
  });

  test('unreadable drafts cannot replace a resumable library', () async {
    final fixture = await _BackupFixture.create();
    addTearDown(fixture.dispose);
    final backup = File(p.join(fixture.root.path, 'draft.gotitbackup'));
    final repo = PracticeRoundRepository(AppDatabase.attach(fixture.liveDb));
    final initial = (await repo.open(1, const BookScope()))!;
    for (final draft in ['[', '{"key":"A"}', '["A",null]']) {
      await fixture.liveDb.update('practice_round_items', {'draft': draft});
      await expectLater(
        fixture.service.exportTo(backup),
        throwsA(_failure(BackupFailure.inconsistentLibrary)),
      );
      await _writeUncheckedSnapshot(fixture, backup);
      await repo.saveDraft(initial.round.id, 1, ['preserved']);
      await expectLater(
        fixture.service.restoreFrom(backup),
        throwsA(_failure(BackupFailure.invalidArchive)),
      );
      expect((await repo.read(initial.round.id)).drafts[1], ['preserved']);
    }
  });

  test(
    'a missing round item fails staged validation before live data changes',
    () async {
      final fixture = await _BackupFixture.create();
      addTearDown(fixture.dispose);
      final backup = File(p.join(fixture.root.path, 'incomplete.gotitbackup'));
      final repo = PracticeRoundRepository(AppDatabase.attach(fixture.liveDb));
      final initial = (await repo.open(1, const BookScope()))!;
      await fixture.liveDb.delete('practice_round_items');
      expect(
        await fixture.liveDb.rawQuery('PRAGMA foreign_key_check'),
        isEmpty,
      );
      await expectLater(
        fixture.service.exportTo(backup),
        throwsA(_failure(BackupFailure.inconsistentLibrary)),
      );
      await _writeUncheckedSnapshot(fixture, backup);
      await fixture.liveDb.insert('practice_round_items', {
        'roundId': initial.round.id,
        'questionId': 1,
        'position': 0,
      });
      await repo.saveDraft(initial.round.id, 1, ['still here']);
      final live = fixture.liveDb;
      await expectLater(
        fixture.service.restoreFrom(backup),
        throwsA(_failure(BackupFailure.invalidArchive)),
      );
      expect(live.isOpen, isTrue);
      expect((await repo.read(initial.round.id)).drafts[1], ['still here']);
    },
  );

  test(
    'legacy SQLite snapshot includes WAL writes and restores assets',
    () async {
      final fixture = await _BackupFixture.create(legacy: true);
      addTearDown(fixture.dispose);
      final backup = File(p.join(fixture.root.path, 'legacy.gotitbackup'));
      await fixture.liveDb.update('books', {'name': 'Last change'});
      final original = fixture.liveDb;
      await fixture.service.exportTo(backup);
      expect(original.isOpen, isFalse);
      expect(fixture.liveDb.isOpen, isTrue);
      await fixture.liveDb.delete('books');
      await fixture.packagesRoot.delete(recursive: true);
      await fixture.service.restoreFrom(backup);
      expect(
        (await fixture.liveDb.query('books')).single['name'],
        'Last change',
      );
      expect(await fixture.asset.readAsString(), 'image-bytes');
    },
  );

  test('cancelling publication keeps the previous export', () async {
    final fixture = await _BackupFixture.create();
    addTearDown(fixture.dispose);
    final backup = File(p.join(fixture.root.path, 'library.gotitbackup'));
    await backup.writeAsString('previous backup');
    await expectLater(
      fixture.service.exportTo(
        backup,
        onProgress: (phase, _) {
          if (phase == BackupPhase.complete) {
            throw const BackupException(
              'Cancelled',
              kind: BackupFailure.cancelled,
            );
          }
        },
      ),
      throwsA(_failure(BackupFailure.cancelled)),
    );
    expect(await backup.readAsString(), 'previous backup');
    expect(await fixture.service.workRoot.list().isEmpty, isTrue);
    expect(
      await fixture.root.list().any(
        (file) => file.path.contains('gotit-output-'),
      ),
      isFalse,
    );
  });

  test(
    'cancelling immediately before install leaves the live connection intact',
    () async {
      final fixture = await _BackupFixture.create();
      addTearDown(fixture.dispose);
      final backup = File(p.join(fixture.root.path, 'library.gotitbackup'));
      await fixture.service.exportTo(backup);
      await fixture.liveDb.update('books', {'name': 'Keep'});
      final original = fixture.liveDb;
      await expectLater(
        fixture.service.restoreFrom(
          backup,
          onProgress: (phase, _) {
            if (phase == BackupPhase.installingBackup) {
              throw const BackupException(
                'Cancelled',
                kind: BackupFailure.cancelled,
              );
            }
          },
        ),
        throwsA(_failure(BackupFailure.cancelled)),
      );
      expect(original.isOpen, isTrue);
      expect((await original.query('books')).single['name'], 'Keep');
      expect(await fixture.marker.exists(), isFalse);
    },
  );

  test('a failed reopen rolls both roots back, including an absent packages directory', () async {
    var attempts = 0;
    final fixture = await _BackupFixture.create(
      beforeReopen: () async {
        if (++attempts == 1) throw StateError('simulated reopen failure');
      },
    );
    addTearDown(fixture.dispose);
    final backup = File(p.join(fixture.root.path, 'library.gotitbackup'));
    await fixture.service.exportTo(backup);
    await fixture.liveDb.update('books', {'name': 'Keep'});
    await fixture.packagesRoot.delete(recursive: true);
    await expectLater(
      fixture.service.restoreFrom(backup),
      throwsA(_failure(BackupFailure.installFailed)),
    );
    expect(attempts, 2);
    expect((await fixture.liveDb.query('books')).single['name'], 'Keep');
    expect(await fixture.asset.exists(), isFalse);
    expect(await fixture.marker.exists(), isFalse);
    expect(await fixture.previousDatabase.exists(), isFalse);
  });

  test('cleanup failure after commit preserves the new database and package assets', () async {
    final fixture = await _BackupFixture.create();
    addTearDown(fixture.dispose);
    final backup = File(p.join(fixture.root.path, 'library.gotitbackup'));
    await fixture.service.exportTo(backup);
    await fixture.liveDb.delete('books');
    await fixture.asset.writeAsString('old image');
    final fault = _FailCleanup(fixture.previousPackages.path);
    await IOOverrides.runWithIOOverrides(
      () => fixture.service.restoreFrom(backup),
      fault,
    );
    expect(fault.attempts, 1);
    expect(await fixture.marker.exists(), isFalse);
    expect(await fixture.previousDatabase.exists(), isFalse);
    expect(await fixture.previousPackages.exists(), isTrue);
    expect(await _bookCount(fixture.liveDb), 1);
    expect(await fixture.asset.readAsString(), 'image-bytes');

    // A stale directory must never become part of another transaction.
    await IOOverrides.runWithIOOverrides(
      () => expectLater(
        fixture.service.restoreFrom(backup),
        throwsA(_failure(BackupFailure.installFailed)),
      ),
      fault,
    );
    expect(fault.attempts, 2);
    expect(await fixture.marker.exists(), isFalse);
    expect(await _bookCount(fixture.liveDb), 1);
    await fixture.liveDb.close();
    await fixture.service.recoverInterruptedRestore();
    expect(await fixture.previousPackages.exists(), isFalse);
    expect(await fixture.asset.readAsString(), 'image-bytes');
  });

  test(
    'interrupted rollback leaves the journal for a safe startup retry',
    () async {
      late final _BackupFixture fixture;
      fixture = await _BackupFixture.create(
        beforeReopen: () async {
          // A directory in place of the new file prevents the rollback rename.
          await File(fixture.databasePath).delete();
          await Directory(fixture.databasePath).create();
          throw StateError('simulated installation failure');
        },
      );
      addTearDown(fixture.dispose);
      final backup = File(p.join(fixture.root.path, 'library.gotitbackup'));
      await fixture.service.exportTo(backup);
      await fixture.liveDb.update('books', {'name': 'Before restore'});
      await fixture.asset.writeAsString('original');
      await expectLater(
        fixture.service.restoreFrom(backup),
        throwsA(_failure(BackupFailure.recoveryRequired)),
      );
      expect(await fixture.marker.exists(), isTrue);
      expect(await fixture.previousDatabase.exists(), isTrue);
      expect(await fixture.previousPackages.exists(), isTrue);
      await expectLater(
        fixture.service.restoreFrom(backup),
        throwsA(_failure(BackupFailure.recoveryRequired)),
      );

      await Directory(fixture.databasePath).delete();
      await File('${fixture.databasePath}-wal').writeAsString('discarded');
      await fixture.service.recoverInterruptedRestore();
      await fixture.service.recoverInterruptedRestore();
      expect(await File('${fixture.databasePath}-wal').exists(), isFalse);
      expect(await fixture.marker.exists(), isFalse);
      final reopened = await databaseFactoryFfi.openDatabase(
        fixture.databasePath,
      );
      addTearDown(reopened.close);
      expect((await reopened.query('books')).single['name'], 'Before restore');
      expect(await fixture.asset.readAsString(), 'original');
    },
  );

  test('AppDatabase blocks lazy opening while suspended', () async {
    final root = await Directory.systemTemp.createTemp('gotit_suspended_');
    addTearDown(() => root.delete(recursive: true));
    final paths = DirectoryAppPaths(root);
    final app = AppDatabase(
      factory: databaseFactoryFfi,
      path: await paths.databaseFile(),
    );
    addTearDown(app.close);
    await app.database;
    await app.suspend();
    await expectLater(app.database, throwsStateError);
    expect(app.isOpen, isFalse);
    await app.resume();
    expect(app.isOpen, isTrue);
  });

  test('archive-only assets survive cleanup and restore until the last test is deleted', () async {
    final fixture = await _BackupFixture.create();
    addTearDown(fixture.dispose);
    AppDatabase app() => AppDatabase.attach(fixture.liveDb);
    PackageService packages() => PackageService(
      paths: DirectoryAppPaths(fixture.root),
      database: app(),
      rootDirectory: fixture.root,
    );
    final repo = StudySessionRepository(app());
    final questions = await QuestionRepository(app()).getQuestions(1);
    for (var i = 0; i < 2; i++) {
      final id = await repo.saveSession(
        StudySession(
          bookId: 1,
          mode: 'Test',
          startTime: i,
          lastActiveTime: i,
          totalQuestions: 1,
        ),
        paper: questions,
      );
      await repo.saveTestSnapshot(
        sessionId: id,
        bookId: 1,
        answers: {},
        currentIndex: 0,
        elapsedSeconds: 10,
        submit: true,
      );
    }
    await fixture.liveDb.delete('books');
    await packages().deletePackage('hash-1');
    await packages().reconcilePendingImports();
    final asset = File(
      p.join(fixture.packagesRoot.path, 'hash-1', 'images', 'diagram.png'),
    );
    expect(await asset.exists(), isTrue);
    final backup = File(p.join(fixture.root.path, 'archive.gotitbackup'));
    await fixture.service.exportTo(backup);
    await asset.delete();
    await fixture.service.restoreFrom(backup);
    final restored = StudySessionRepository(app());
    final history = await restored.getAllCompletedTests();
    expect(history, hasLength(2));
    expect(
      (await restored.getTestQuestions(history.first.id)).values.single.content,
      'Question',
    );
    await restored.deleteSession(history.first.id);
    await packages().deletePackage('hash-1');
    expect(await asset.readAsString(), 'image-bytes');
    await restored.deleteSession(history.last.id);
    await packages().deletePackage('hash-1');
    expect(await asset.exists(), isFalse);
  });

  test('promotes the rollback database after an interrupted restore', () async {
    final fixture = await _BackupFixture.create();
    addTearDown(fixture.dispose);

    await fixture.liveDb.close();
    final live = File(fixture.databasePath);
    await live.copy('${fixture.databasePath}.pre-restore');
    await live.delete();
    expect(await live.exists(), isFalse);

    await fixture.service.recoverInterruptedRestore();

    expect(await live.exists(), isTrue);
    expect(await File('${fixture.databasePath}.pre-restore').exists(), isFalse);
    final reopened = await databaseFactoryFfi.openDatabase(
      fixture.databasePath,
      options: OpenDatabaseOptions(readOnly: true),
    );
    addTearDown(reopened.close);
    expect(await _bookCount(reopened), 1);
  });

  group('startup restore cleanup', () {
    late _BackupFixture fixture;
    late File live;
    late File oldImage;

    setUp(() async {
      fixture = await _BackupFixture.create();
      addTearDown(fixture.dispose);
      await fixture.liveDb.close();
      live = File(fixture.databasePath);
      await live.copy(fixture.previousDatabase.path);
      oldImage = File(
        p.join(
          fixture.previousPackages.path,
          'hash-1',
          'images',
          'diagram.png',
        ),
      );
      await oldImage.parent.create(recursive: true);
      await oldImage.writeAsString('earlier image');
    });

    Future<void> changeLive(Future<void> Function(Database) update) async {
      final db = await databaseFactoryFfi.openDatabase(live.path);
      try {
        await update(db);
      } finally {
        await db.close();
      }
    }

    // Recreate interrupted shutdown without the checkpoint on close.
    Future<void> writeWal(
      File file,
      Future<void> Function(Database) change,
    ) async {
      final wal = File('${file.path}-wal');
      final db = await databaseFactoryFfi.openDatabase(file.path);
      late List<int> mainBytes;
      late List<int> walBytes;
      try {
        await db.rawQuery('PRAGMA journal_mode = WAL');
        await db.rawQuery('PRAGMA wal_autocheckpoint = 0');
        await db.rawQuery('PRAGMA wal_checkpoint(TRUNCATE)');
        await change(db);
        mainBytes = await file.readAsBytes();
        walBytes = await wal.readAsBytes();
      } finally {
        await db.close();
      }
      expect(walBytes, isNotEmpty);
      await file.writeAsBytes(mainBytes);
      await wal.writeAsBytes(walBytes);
    }

    Future<void> expectPreserved() async {
      final files = [
        for (final file in [live, fixture.previousDatabase]) ...[
          file,
          for (final suffix in ['-wal', '-journal'])
            if (await File('${file.path}$suffix').exists())
              File('${file.path}$suffix'),
        ],
        fixture.asset,
        oldImage,
        fixture.marker,
      ];
      Future<List<List<int>?>> contents() async => [
        for (final file in files)
          if (await file.exists()) await file.readAsBytes() else null,
      ];
      final before = await contents();
      await expectLater(
        fixture.service.recoverInterruptedRestore(),
        throwsA(_failure(BackupFailure.recoveryRequired)),
      );
      expect(await contents(), before);
    }

    test(
      'a zero-byte live file cannot retire the last good database',
      () async {
        await live.writeAsBytes([]);
        await expectPreserved();
      },
    );

    test('an empty SQLite file with a version is not a library', () async {
      await live.delete();
      await changeLive((db) => db.setVersion(AppDatabase.schemaVersion));
      expect(await live.length(), greaterThan(0));
      await expectPreserved();
    });

    test('a library missing an answers table retains both copies', () async {
      await changeLive((db) => db.execute('DROP TABLE user_answers'));
      await expectPreserved();
    });

    test(
      'the legacy validation copy includes changes only in the WAL',
      () async {
        await live.delete();
        await changeLive((db) async {
          await createSchemaV1(db);
          await AppDatabase.migrator.migrate(db, 1, 4);
          await db.setVersion(4);
        });
        await writeWal(live, (db) => db.execute('DROP TABLE user_answers'));
        await expectPreserved();
      },
    );

    for (final interrupted in [true, false]) {
      final phase = interrupted ? 'rollback' : 'cleanup';
      test(
        '$phase preserves the saved database with outstanding WAL',
        () async {
          if (interrupted) await fixture.marker.writeAsString('{}');
          await writeWal(fixture.previousDatabase, (db) async {
            await db.update('books', {'name': 'only in WAL'});
          });
          await expectPreserved();
        },
      );
    }

    test('rollback leaves the saved database with its journal', () async {
      await fixture.marker.writeAsString('{}');
      await File('${fixture.previousDatabase.path}-journal')
          .writeAsBytes([1, 2]);
      await expectPreserved();
    });

    test('empty sidecars do not block a normal rollback', () async {
      await fixture.marker.writeAsString('{}');
      await File('${fixture.previousDatabase.path}-wal').create();
      await File('${fixture.previousDatabase.path}-journal').create();
      final before = await fixture.previousDatabase.readAsBytes();
      await fixture.service.recoverInterruptedRestore();
      expect(await live.readAsBytes(), before);
      expect(await fixture.asset.readAsString(), 'earlier image');
      expect(await fixture.marker.exists(), isFalse);
    });

    for (final version in [0, AppDatabase.schemaVersion + 1]) {
      test('an unsupported version $version preserves all data', () async {
        await changeLive((db) => db.setVersion(version));
        await expectPreserved();
      });
    }

    test('a package-only rollback copy survives a missing database', () async {
      await fixture.previousDatabase.delete();
      await live.delete();
      await expectPreserved();
    });

    test('a package-only rollback copy survives a corrupt database', () async {
      await fixture.previousDatabase.delete();
      await live.writeAsString('unreadable');
      await expectPreserved();
    });

    test('a missing asset root is recovered for a valid library', () async {
      await fixture.previousDatabase.delete();
      await fixture.packagesRoot.delete(recursive: true);
      await changeLive((db) async {
        await db.update('questions', {
          'content': '![chart](images/diagram.png)',
        });
      });
      final before = await live.readAsBytes();
      await fixture.service.recoverInterruptedRestore();
      expect(await live.readAsBytes(), before);
      expect(await fixture.asset.readAsString(), 'earlier image');
      expect(await fixture.previousPackages.exists(), isFalse);
    });

    test('the old tree may hold the last copy of a referenced image', () async {
      await fixture.previousDatabase.delete();
      await changeLive((db) async {
        await db.update('questions', {
          'content': '![chart](images/diagram.png)',
        });
      });
      await fixture.asset.delete();
      await expectPreserved();
    });

    test(
      'an invalid rollback database never overwrites the installed copy',
      () async {
        await fixture.marker.writeAsString('{}');
        await fixture.previousDatabase.writeAsBytes([]);
        await expectPreserved();
      },
    );

    for (var version = 1; version <= AppDatabase.schemaVersion; version++) {
      test('an empty v$version library can retire stale copies', () async {
        await live.delete();
        await changeLive((db) async {
          await createSchemaV1(db);
          await AppDatabase.migrator.migrate(db, 1, version);
          await db.setVersion(version);
        });
        final before = await live.readAsBytes();
        await fixture.service.recoverInterruptedRestore();
        expect(await live.readAsBytes(), before);
        expect(await fixture.asset.readAsString(), 'image-bytes');
        expect(await fixture.previousDatabase.exists(), isFalse);
        expect(await fixture.previousPackages.exists(), isFalse);
      });
    }
  });

  test(
    'startup preserves both copies when the committed database is unreadable',
    () async {
      final fixture = await _BackupFixture.create();
      addTearDown(fixture.dispose);
      await fixture.liveDb.close();
      final live = File(fixture.databasePath);
      await live.rename(fixture.previousDatabase.path);
      await live.writeAsString('cannot read this database');
      await expectLater(
        fixture.service.recoverInterruptedRestore(),
        throwsA(_failure(BackupFailure.recoveryRequired)),
      );
      expect(await live.readAsString(), 'cannot read this database');
      final previous = await databaseFactoryFfi.openDatabase(
        fixture.previousDatabase.path,
        options: OpenDatabaseOptions(readOnly: true),
      );
      addTearDown(previous.close);
      expect(await _bookCount(previous), 1);
    },
  );

  test('rolls back both roots when a restore marker exists', () async {
    final fixture = await _BackupFixture.create();
    addTearDown(fixture.dispose);

    await fixture.liveDb.close();
    final live = File(fixture.databasePath);
    await live.copy('${fixture.databasePath}.pre-restore');
    await live.delete();

    await fixture.packagesRoot.rename(
      '${fixture.packagesRoot.path}.pre-restore',
    );
    await fixture.packagesRoot.create(recursive: true);
    await File(p.join(fixture.packagesRoot.path, 'partial.txt'))
        .writeAsString('partial');
    await File('${fixture.databasePath}.restore-marker').writeAsString('{}');

    await fixture.service.recoverInterruptedRestore();

    expect(await live.exists(), isTrue);
    expect(
      await File('${fixture.databasePath}.restore-marker').exists(),
      isFalse,
    );
    expect(
      await File(
        p.join(fixture.packagesRoot.path, 'hash-1', 'images', 'diagram.png'),
      ).exists(),
      isTrue,
    );
    expect(
      await File(p.join(fixture.packagesRoot.path, 'partial.txt')).exists(),
      isFalse,
    );

    final reopened = await databaseFactoryFfi.openDatabase(
      fixture.databasePath,
      options: OpenDatabaseOptions(readOnly: true),
    );
    addTearDown(reopened.close);
    expect(await _bookCount(reopened), 1);
  });

  test('rejects a backup whose database digest does not match', () async {
    final fixture = await _BackupFixture.create();
    addTearDown(fixture.dispose);

    final backup = File(p.join(fixture.root.path, 'tampered.gotitbackup'));
    final dbBytes = await File(fixture.databasePath).readAsBytes();
    final manifest = BackupManifest(
      schemaVersion: AppDatabase.schemaVersion,
      appVersion: '1.0.0+1',
      createdAt: 1,
      databaseSha256: List.filled(64, '0').join(),
      bookCount: 1,
      questionCount: 1,
    );
    await _writeArchive(backup, manifest, dbBytes);

    await expectLater(
      fixture.service.restoreFrom(backup),
      throwsA(
        isA<BackupException>().having(
          (error) => error.message,
          'message',
          contains('digest'),
        ),
      ),
    );
    expect(await _bookCount(fixture.liveDb), 1);
  });

  test('rejects archive entries that escape the staging root', () async {
    final fixture = await _BackupFixture.create();
    addTearDown(fixture.dispose);

    final backup = File(p.join(fixture.root.path, 'traversal.gotitbackup'));
    final dbBytes = await File(fixture.databasePath).readAsBytes();
    final manifest = BackupManifest(
      schemaVersion: AppDatabase.schemaVersion,
      appVersion: '1.0.0+1',
      createdAt: 1,
      databaseSha256: sha256.convert(dbBytes).toString(),
      bookCount: 1,
      questionCount: 1,
    );
    final archive = Archive()
      ..add(ArchiveFile.string('manifest.json', jsonEncode(manifest.toJson())))
      ..add(ArchiveFile('quiz.db', dbBytes.length, dbBytes))
      ..add(ArchiveFile.string('../escape.txt', 'nope'));
    await backup.writeAsBytes(ZipEncoder().encode(archive));

    await expectLater(
      fixture.service.restoreFrom(backup),
      throwsA(
        isA<BackupException>().having(
          (error) => error.message,
          'message',
          contains('unsafe path'),
        ),
      ),
    );
    expect(await _bookCount(fixture.liveDb), 1);
  });

  test('rejects a damaged image before closing the live library', () async {
    final fixture = await _BackupFixture.create();
    addTearDown(fixture.dispose);
    final backup = File(p.join(fixture.root.path, 'damaged.gotitbackup'));
    await fixture.service.exportTo(backup);
    const marker = 'uncompressed asset payload';
    final archive = ZipDecoder().decodeBytes(await backup.readAsBytes());
    archive.add(
      ArchiveFile.string('packages/hash-1/images/extra.png', marker)
        ..compression = CompressionType.none,
    );
    final bytes = ZipEncoder().encode(archive);
    final offset = latin1.decode(bytes).indexOf(marker);
    expect(offset, isNonNegative);
    bytes[offset] ^= 1;
    await backup.writeAsBytes(bytes);

    final original = fixture.liveDb;
    await expectLater(
      fixture.service.restoreFrom(backup),
      throwsA(_failure(BackupFailure.invalidArchive)),
    );
    expect(original.isOpen, isTrue);
    expect(await _bookCount(original), 1);
    expect(await fixture.asset.readAsString(), 'image-bytes');
    expect(await fixture.marker.exists(), isFalse);
  });

  for (final path in ['quiz.db-wal', 'packages/.pending/hash-1']) {
    test('rejects journals in the archive ($path)', () async {
      final fixture = await _BackupFixture.create();
      addTearDown(fixture.dispose);
      final backup = File(p.join(fixture.root.path, 'extra.gotitbackup'));
      await fixture.service.exportTo(backup);
      final archive = ZipDecoder().decodeBytes(await backup.readAsBytes())
        ..add(ArchiveFile.string(path, 'unexpected'));
      await backup.writeAsBytes(ZipEncoder().encode(archive));
      await expectLater(
        fixture.service.restoreFrom(backup),
        throwsA(_failure(BackupFailure.invalidArchive)),
      );
      expect(await fixture.marker.exists(), isFalse);
      expect(await _bookCount(fixture.liveDb), 1);
    });
  }

  test(
    'rejects an incomplete schema before installing a valid SQLite file',
    () async {
      final fixture = await _BackupFixture.create();
      addTearDown(fixture.dispose);
      final path = p.join(fixture.root.path, 'incomplete.db');
      final db = await databaseFactoryFfi.openDatabase(path);
      await db.setVersion(AppDatabase.schemaVersion);
      await db.close();
      final bytes = await File(path).readAsBytes();
      final backup = File(p.join(fixture.root.path, 'incomplete.gotitbackup'));
      await _writeArchive(
        backup,
        BackupManifest(
          schemaVersion: AppDatabase.schemaVersion,
          appVersion: 'test',
          createdAt: 1,
          databaseSha256: sha256.convert(bytes).toString(),
          bookCount: 0,
          questionCount: 0,
        ),
        bytes,
      );
      final original = fixture.liveDb;
      await expectLater(
        fixture.service.restoreFrom(backup),
        throwsA(_failure(BackupFailure.invalidArchive)),
      );
      expect(original.isOpen, isTrue);
      expect(await _bookCount(original), 1);
    },
  );

  test('rejects a backup from a newer schema version', () async {
    final fixture = await _BackupFixture.create();
    addTearDown(fixture.dispose);

    final backup = File(p.join(fixture.root.path, 'schema.gotitbackup'));
    final dbBytes = await File(fixture.databasePath).readAsBytes();
    final manifest = BackupManifest(
      schemaVersion: AppDatabase.schemaVersion + 1,
      appVersion: '1.0.0+1',
      createdAt: 1,
      databaseSha256: sha256.convert(dbBytes).toString(),
      bookCount: 1,
      questionCount: 1,
    );
    await _writeArchive(backup, manifest, dbBytes);

    await expectLater(
      fixture.service.restoreFrom(backup),
      throwsA(
        isA<BackupException>().having(
          (error) => error.message,
          'message',
          contains('schema'),
        ),
      ),
    );
    expect(await _bookCount(fixture.liveDb), 1);
  });

  for (final version in [1, 2, 3, 4]) {
    test(
      'upgrades a v$version backup in staging before installing it',
      () async {
        final fixture = await _BackupFixture.create();
        addTearDown(fixture.dispose);

        final v1Path = p.join(fixture.root.path, 'v1.db');
        final v1 = await databaseFactoryFfi.openDatabase(
          v1Path,
          options: OpenDatabaseOptions(
            version: 1,
            onCreate: (db, version) => createSchemaV1(db),
          ),
        );
        await v1.insert('books', {
          'id': 7,
          'contentHash': 'hash-v1',
          'sourceName': 'v1.ezp',
          'createdAt': 1,
          'updatedAt': 1,
        });
        await v1.insert('questions', {
          'id': 70,
          'bookId': 7,
          'content': 'Q',
          'questionType': 'fill_blank',
        });
        await v1.insert('user_answers', {
          'questionId': 70,
          'bookId': 7,
          'response': '["A"]',
          'isCorrect': 0,
          'isMarked': 1,
          'answeredAt': 5,
        });
        await v1.close();

        if (version > 1) {
          final old = await databaseFactoryFfi.openDatabase(
            v1Path,
            options: OpenDatabaseOptions(
              version: version,
              onConfigure: AppDatabase.configureConnection,
              onUpgrade: AppDatabase.migrator.migrate,
            ),
          );
          await old.insert('questions', {
            'id': 71,
            'bookId': 7,
            'content': 'Second',
            'questionType': 'fill_blank',
          });
          await old.insert('study_sessions', {
            'bookId': 7,
            'mode': 'Practice',
            'startTime': 2,
            'lastActiveTime': 5,
            'currentIndex': 1,
            'totalQuestions': 2,
            'isCompleted': 0,
            'isActive': 1,
          });
          await old.close();
        }
        final dbBytes = await File(v1Path).readAsBytes();
        final backup = File(p.join(fixture.root.path, 'v1.gotitbackup'));
        await _writeArchive(
          backup,
          BackupManifest(
            schemaVersion: version,
            appVersion: '1.0.1+2',
            createdAt: 1,
            databaseSha256: sha256.convert(dbBytes).toString(),
            bookCount: 1,
            questionCount: version == 1 ? 1 : 2,
          ),
          dbBytes,
        );

        final published = await backup.readAsBytes();
        await fixture.service.restoreFrom(backup);
        expect(await backup.readAsBytes(), published);

        final live = fixture.liveDb;
        expect(await live.getVersion(), AppDatabase.schemaVersion);
        expect(
          await live.rawQuery(
            "SELECT name FROM sqlite_master WHERE tbl_name = 'srs_reviews'",
          ),
          isEmpty,
        );
        expect(await live.query('starred_questions'), [
          {'questionId': 70, 'bookId': 7, 'starredAt': 5},
        ]);
        final answer = (await live.query('user_answers')).single;
        expect(answer['isCorrect'], 0);
        expect(answer.keys, isNot(contains('isMarked')));
        final history = (await live.query('answer_attempts')).single;
        expect(history['roundId'], isNull);
        expect(history['questionId'], 70);
        expect(history['response'], '["A"]');
        expect(history['answeredAt'], 5);
        if (version == 1) {
          expect(await live.query('practice_rounds'), isEmpty);
        } else {
          final rounds = PracticeRoundRepository(AppDatabase.attach(live));
          final active = (await rounds.mostRecentActive())!;
          expect(active.isLegacy, isTrue);
          expect(active.currentIndex, 1);
          final paper = await rounds.read(active.id);
          expect(paper.questionIds, [70, 71]);
          expect(paper.answers.keys, [70]);
        }
        final tables = await live.rawQuery(
          "SELECT name FROM sqlite_master WHERE name = 'collections'",
        );
        expect(tables, isEmpty);
      },
    );
  }
}

Matcher _failure(BackupFailure kind) =>
    isA<BackupException>().having((error) => error.kind, 'kind', kind);

/// Only the version report is simulated. The fallback runs against on-disk
/// SQLite with WAL enabled, including checkpoint, close and compaction.
class _LegacyDatabase extends Fake implements Database {
  final Database _delegate;

  _LegacyDatabase(this._delegate);

  @override
  Future<List<Map<String, Object?>>> rawQuery(
    String sql, [
    List<Object?>? arguments,
  ]) {
    if (sql == 'SELECT sqlite_version()') {
      return Future.value([
        {'sqlite_version()': '3.18.0'},
      ]);
    }
    return _delegate.rawQuery(sql, arguments);
  }
}

/// Deterministically reject just the obsolete directory deletion, including
/// on CI hosts that can write through read-only directory permissions.
final class _FailCleanup extends IOOverrides {
  final String path;
  int attempts = 0;

  _FailCleanup(this.path);

  @override
  Directory createDirectory(String path) {
    final directory = super.createDirectory(path);
    if (path != this.path) return directory;
    return _UndeletableDirectory(directory, () => attempts++);
  }
}

class _UndeletableDirectory extends Fake implements Directory {
  final Directory directory;
  final void Function() onDelete;

  _UndeletableDirectory(this.directory, this.onDelete);

  @override
  String get path => directory.path;

  @override
  Future<bool> exists() => directory.exists();

  @override
  Future<FileSystemEntity> delete({bool recursive = false}) async {
    onDelete();
    throw FileSystemException('Simulated cleanup failure', path);
  }
}

class _DatabaseHandle {
  late Database db;
}

class _BackupFixture {
  final Directory root;
  final String databasePath;
  final Directory packagesRoot;
  final BackupService service;
  final _DatabaseHandle _handle;

  _BackupFixture({
    required this.root,
    required this.databasePath,
    required this.packagesRoot,
    required this.service,
    required this._handle,
  });

  Database get liveDb => _handle.db;

  File get asset => assetFor(1);
  File assetFor(int id) =>
      File(p.join(packagesRoot.path, 'hash-$id', 'images', 'diagram.png'));
  File get marker => File('$databasePath.restore-marker');
  File get previousDatabase => File('$databasePath.pre-restore');
  Directory get previousPackages =>
      Directory('${packagesRoot.path}.pre-restore');

  static Future<_BackupFixture> create({
    bool legacy = false,
    Future<void> Function()? beforeReopen,
  }) async {
    final root = await Directory.systemTemp.createTemp('gotit_backup_test_');
    final databasePath = p.join(root.path, 'quiz.db');
    final packagesRoot = Directory(p.join(root.path, 'packages'));
    final workRoot = Directory(p.join(root.path, 'work'))..createSync();

    Future<Database> open() => databaseFactoryFfi.openDatabase(
      databasePath,
      options: OpenDatabaseOptions(
        version: AppDatabase.schemaVersion,
        onConfigure: AppDatabase.configureConnection,
        onCreate: (db, version) => AppDatabase.createSchema(db),
      ),
    );

    final handle = _DatabaseHandle();
    handle.db = await open();
    final service = BackupService(
      databasePath: databasePath,
      packagesRoot: packagesRoot,
      workRoot: workRoot,
      liveDatabase: () async => legacy ? _LegacyDatabase(handle.db) : handle.db,
      closeDatabase: () async {
        await handle.db.close();
      },
      reopenDatabase: () async {
        await beforeReopen?.call();
        handle.db = await open();
      },
      appVersion: '1.0.0+1',
      schemaVersion: AppDatabase.schemaVersion,
      factory: databaseFactoryFfi,
    );

    final fixture = _BackupFixture(
      root: root,
      databasePath: databasePath,
      packagesRoot: packagesRoot,
      service: service,
      handle: handle,
    );
    await fixture.addBank(1);
    return fixture;
  }

  Future<void> addBank(int id) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await liveDb.insert('books', {
      'id': id,
      'contentHash': 'hash-$id',
      'sourceName': id == 1 ? 'demo.ezp' : 'bank-$id.ezp',
      'name': id == 1 ? 'Demo Bank' : 'Bank $id',
      'totalQuestions': 1,
      'totalNodes': 1,
      'sortOrder': id - 1,
      'createdAt': now,
      'updatedAt': now,
    });
    await liveDb.insert('questions', {
      'id': id,
      'bookId': id,
      'content': id == 1 ? 'Question' : 'Question $id',
      'choices': '[]',
      'answer': '["A"]',
      'questionType': 'fill_blank',
      'format': 'markdown',
      'sortOrder': 0,
    });
    final image = assetFor(id);
    await image.parent.create(recursive: true);
    await image.writeAsString(id == 1 ? 'image-bytes' : 'image $id');
  }

  Future<int> addRetry(int id) async {
    final rounds = PracticeRoundRepository(AppDatabase.attach(liveDb));
    final initial = (await rounds.open(id, const BookScope()))!;
    await rounds.submit(
      initial.round.id,
      UserAnswer(
        bookId: id,
        questionId: id,
        answeredAt: 10,
        isCorrect: false,
        responses: ['B'],
      ),
    );
    final retry = (await rounds.open(
      id,
      const ReviewScope(ReviewSet.mistakes),
    ))!;
    await rounds.saveDraft(retry.round.id, id, ['pending']);
    return retry.round.id;
  }

  Future<void> addHistory(int id) async {
    final chatId = await liveDb.insert('ai_chat_sessions', {
      'questionId': id,
      'createdAt': 1,
    });
    await liveDb.insert('ai_chat_history', {
      'sessionId': chatId,
      'text': 'private chat $id',
      'isUser': 1,
      'timestamp': 1,
    });
    final app = AppDatabase.attach(liveDb);
    final tests = StudySessionRepository(app);
    final sessionId = await tests.saveSession(
      StudySession(
        bookId: id,
        mode: 'Test',
        startTime: 1,
        lastActiveTime: 1,
        totalQuestions: 1,
      ),
      paper: await QuestionRepository(app).getQuestions(id),
    );
    await tests.saveTestSnapshot(
      sessionId: sessionId,
      bookId: id,
      answers: {},
      currentIndex: 0,
      elapsedSeconds: 10,
      submit: true,
    );
  }

  Future<void> dispose() async {
    try {
      await liveDb.close();
    } catch (_) {}
    await root.delete(recursive: true);
  }
}

Future<int> _bookCount(Database db) async =>
    Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM books')) ?? 0;

Future<int> _questionCount(Database db) async =>
    Sqflite.firstIntValue(
      await db.rawQuery('SELECT COUNT(*) FROM questions'),
    ) ??
    0;

// Archives created before the export checks may contain inconsistent records
// even when the ZIP, SQLite file and digest are all intact.
Future<void> _writeUncheckedSnapshot(
  _BackupFixture source,
  File target, {
  bool single = false,
}) async {
  final file = File(p.join(source.root.path, 'unchecked.db'));
  if (await file.exists()) await file.delete();
  await source.liveDb.execute('VACUUM INTO ?', [file.path]);
  final bytes = await file.readAsBytes();
  await _writeArchive(
    target,
    BackupManifest(
      isSingleBank: single,
      schemaVersion: AppDatabase.schemaVersion,
      appVersion: 'test',
      createdAt: 1,
      databaseSha256: sha256.convert(bytes).toString(),
      bookCount: await _bookCount(source.liveDb),
      questionCount: await _questionCount(source.liveDb),
    ),
    bytes,
  );
}

Future<void> _writeArchive(
  File file,
  BackupManifest manifest,
  List<int> databaseBytes,
) async {
  final archive = Archive()
    ..add(ArchiveFile.string('manifest.json', jsonEncode(manifest.toJson())))
    ..add(ArchiveFile('quiz.db', databaseBytes.length, databaseBytes));
  await file.writeAsBytes(ZipEncoder().encode(archive));
}
