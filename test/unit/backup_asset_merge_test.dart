import 'dart:convert';
import 'dart:io';

import 'package:ezp/ezp.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/data/database/app_database.dart';
import 'package:gotit/data/models/book.dart';
import 'package:gotit/data/models/practice_scope.dart';
import 'package:gotit/data/models/study_session.dart';
import 'package:gotit/data/models/user_answer.dart';
import 'package:gotit/data/repositories/book_repository.dart';
import 'package:gotit/data/repositories/practice_round_repository.dart';
import 'package:gotit/data/repositories/question_repository.dart';
import 'package:gotit/data/repositories/study_session_repository.dart';
import 'package:gotit/domain/services/backup_service.dart';
import 'package:gotit/domain/services/package_service.dart';
import 'package:gotit/platform/app_paths.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  const image = 'images/chart.svg';
  const chart =
      '<svg xmlns="http://www.w3.org/2000/svg">'
      '<circle r="10" fill="#ff0000"/></svg>';
  final changed = chart.replaceFirst('#ff0000', '#0000ff');
  late DirectoryAppPaths paths;
  late AppDatabase database;
  late Directory packages;
  late File backup;
  late BackupService service;
  late PackageService importer;
  late BookRepository books;
  late StudySessionRepository tests;

  setUp(() async {
    final root = await Directory.systemTemp.createTemp('gotit-bank-assets-');
    addTearDown(() => root.delete(recursive: true));
    paths = DirectoryAppPaths(root);
    packages = await paths.packagesRoot();
    database = AppDatabase(
      factory: databaseFactoryFfi,
      path: await paths.databaseFile(),
    );
    addTearDown(database.close);
    backup = File(p.join(root.path, 'bank.gotitbackup'));
    service = await BackupService.create(
      paths: paths,
      database: database,
      appVersion: 'test',
    );
    importer = PackageService(paths: paths, database: database);
    books = BookRepository(database);
    tests = StudySessionRepository(database);
  });

  Future<Book> addBank(String name, {bool withImage = true}) async {
    final bytes = const EzpWriter().write(
      {
        'format': 'ezp',
        'version': 2,
        'name': name,
        'nodes': [
          {
            'title': 'Colors',
            'questions': [
              {
                'type': 'multiple_choice',
                'content': withImage
                    ? 'What color? ![chart]($image)'
                    : 'Pick red',
                'choices': [
                  {'key': 'A', 'content': 'Red'},
                  {'key': 'B', 'content': 'Blue'},
                ],
                'answer': 'A',
              },
            ],
          },
        ],
      },
      assets: {if (withImage) image: utf8.encode(chart)},
    );
    final result = await importer.importArchiveBytes(bytes, '$name.ezp');
    expect(result.isSuccess, isTrue, reason: result.errorMessage);
    return (await books.getBookById(result.bookId!))!;
  }

  File asset(Book book, [String path = image]) =>
      File(p.join(packages.path, book.contentHash, path));

  Future<File> markPending(Book book) async {
    final marker = File(p.join(packages.path, '.pending', book.contentHash));
    await marker.parent.create(recursive: true);
    return marker.writeAsString(jsonEncode({'sourceName': book.sourceName}));
  }

  Future<void> restart() async {
    await database.close();
    await service.recoverInterruptedRestore();
    await database.database;
    await importer.reconcilePendingImports();
  }

  Future<int> submitTest(Book book) async {
    final id = await tests.saveSession(
      StudySession(
        bookId: book.id,
        mode: 'Test',
        startTime: 1,
        lastActiveTime: 1,
        totalQuestions: 1,
      ),
      paper: await QuestionRepository(database).getQuestions(book.id),
    );
    await tests.saveTestSnapshot(
      sessionId: id,
      bookId: book.id,
      answers: {},
      currentIndex: 0,
      elapsedSeconds: 10,
      submit: true,
    );
    return id;
  }

  test('startup rolls back only the unrelated unfinished import', () async {
    final bank = await addBank('text', withImage: false);
    final rounds = PracticeRoundRepository(database);
    final round = (await rounds.open(bank.id, const BookScope()))!;
    await rounds.submit(
      round.round.id,
      UserAnswer(
        bookId: bank.id,
        questionId: round.questionIds.single,
        responses: ['B'],
        isCorrect: false,
        answeredAt: 10,
      ),
    );
    await service.exportTo(backup, bookId: bank.id);
    await books.deleteBook(bank.id);
    final stale = await markPending(bank);
    final keep = await addBank('keep');
    final incomplete = await addBank('interrupted');
    final pending = await markPending(incomplete);
    // Simulate interruption after inserting the book and before publishing
    // its files. The unrelated import still needs startup reconciliation.
    final staging = Directory(p.join(packages.path, '.staging'));
    await staging.create();
    await Directory(p.join(packages.path, incomplete.contentHash))
        .rename(p.join(staging.path, incomplete.contentHash));
    final orphan = File(p.join(packages.path, 'abandoned', 'tmp'));
    await orphan.parent.create();
    await orphan.writeAsString('leftover');

    await service.restoreFrom(
      backup,
      confirmBank: (_, exists) async => !exists,
    );
    expect(await stale.exists(), isFalse);
    expect(await pending.exists(), isTrue);
    expect(await staging.exists(), isFalse);
    expect(await orphan.exists(), isFalse);
    expect(await books.getBookById(incomplete.id), isNotNull);
    await restart();
    expect(await pending.exists(), isFalse);
    expect(await books.getBookById(incomplete.id), isNull);
    expect(await books.getBooks(), hasLength(2));
    expect((await books.getBookById(keep.id))!.contentHash, keep.contentHash);
    expect(await asset(keep).readAsString(), chart);
    final restored = (await books.getBookByContentHash(bank.contentHash))!;
    final history = (await rounds.list()).single;
    expect(history.bookId, restored.id);
    expect((await rounds.read(history.id)).answers.values.single.responses, [
      'B',
    ]);
  });

  test(
    'replacement uses only incoming files when no older test survives',
    () async {
      final bank = await addBank('colors');
      await submitTest(bank);
      await service.exportTo(backup, bookId: bank.id);
      await asset(bank).writeAsString(changed);
      final old = await asset(bank, 'obsolete').writeAsString('old');
      await service.restoreFrom(
        backup,
        confirmBank: (_, exists) async => exists,
      );
      expect(await asset(bank).readAsString(), chart);
      expect(await old.exists(), isFalse);
      final restored = (await books.getBooks()).single;
      expect((await tests.getAllCompletedTests()).single.bookId, restored.id);
    },
  );

  test(
    'shared images and local archive files survive restore and restart',
    () async {
      final bank = await addBank('colors');
      await service.exportTo(backup, bookId: bank.id);
      final id = await submitTest(bank);
      await books.deleteBook(bank.id);
      final other = await asset(bank, 'images/legacy.svg').writeAsString(chart);
      final stale = await markPending(bank);
      await service.restoreFrom(
        backup,
        confirmBank: (_, exists) async => !exists,
      );
      expect(await stale.exists(), isFalse);
      await restart();
      expect((await books.getBooks()).single.contentHash, bank.contentHash);
      expect((await tests.getSessionById(id))!.bookId, isNull);
      expect(await asset(bank).readAsString(), chart);
      expect(await other.readAsString(), chart);
    },
  );

  for (final replace in [false, true]) {
    test(
      'conflicting shared image aborts before installation, replace=$replace',
      () async {
        final bank = await addBank('colors');
        await service.exportTo(backup, bookId: bank.id);
        final id = await submitTest(bank);
        await books.deleteBook(bank.id);
        final existing = replace ? await addBank('colors') : null;
        final keep = await addBank('keep');
        final marker = await markPending(bank);
        // A difference in content with exactly the same file length.
        await asset(bank).writeAsString(changed);
        final live = await database.database;
        final phases = <BackupPhase>[];
        await expectLater(
          service.restoreFrom(
            backup,
            confirmBank: (_, exists) async => exists == replace,
            onProgress: (phase, _) => phases.add(phase),
          ),
          throwsA(
            isA<BackupException>().having(
              (error) => error.kind,
              'kind',
              BackupFailure.invalidArchive,
            ),
          ),
        );
        expect(phases, isNot(contains(BackupPhase.installingBackup)));
        expect(live.isOpen, isTrue);
        expect(await marker.exists(), isTrue);
        expect(await asset(bank).readAsString(), changed);
        expect(await asset(keep).readAsString(), chart);
        expect((await tests.getSessionById(id))!.bookId, isNull);
        expect(
          (await tests.getTestQuestions(id)).values.single.content,
          contains(image),
        );
        expect(
          (await books.getBookByContentHash(bank.contentHash))?.id,
          existing?.id,
        );
        expect(await (await paths.workRoot()).list().isEmpty, isTrue);
      },
    );
  }
}
