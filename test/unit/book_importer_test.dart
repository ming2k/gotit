import 'package:ezp/ezp.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/data/database/app_database.dart';
import 'package:gotit/data/repositories/book_repository.dart';
import 'package:gotit/data/repositories/node_repository.dart';
import 'package:gotit/data/repositories/question_repository.dart';
import 'package:gotit/domain/services/book_importer.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../support/sqlite.dart';

Map<String, dynamic> _package({
  List<dynamic>? nodes,
  int version = 2,
  String name = 'Bank',
}) => {
  'format': 'ezp',
  'version': version,
  'name': name,
  'nodes':
      nodes ??
      [
        {
          'title': 'Chapter',
          'questions': [
            {
              'type': 'multiple_choice',
              'content': 'Q',
              'choices': [
                {'key': 'A', 'content': 'a'},
                {'key': 'B', 'content': 'b'},
              ],
              'answer': 'A',
            },
          ],
        },
      ],
};

void main() {
  setUpAll(useFfiSqlite);

  group('BookImporter', () {
    late Database db;
    late AppDatabase appDb;
    late BookImporter importer;
    late BookRepository bookRepo;
    late NodeRepository nodeRepo;
    late QuestionRepository questionRepo;

    setUp(() async {
      db = await databaseFactory.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: AppDatabase.schemaVersion,
          onConfigure: (db) async => db.execute('PRAGMA foreign_keys = ON;'),
          onCreate: (db, version) async => AppDatabase.createSchema(db),
        ),
      );
      appDb = AppDatabase.attach(db);
      importer = BookImporter(appDb);
      bookRepo = BookRepository(appDb);
      nodeRepo = NodeRepository(appDb);
      questionRepo = QuestionRepository(appDb);
    });

    tearDown(() async {
      await db.close();
    });

    test(
      'imports a hierarchy with deterministic ids and subtree counts',
      () async {
        final parsed = PackageValidator.parse(
          _package(
            nodes: [
              {
                'title': 'Root',
                'questions': [
                  {'type': 'fill_blank', 'content': '1 ___', 'answer': 'a'},
                  {'type': 'fill_blank', 'content': '2 ___', 'answer': 'b'},
                ],
                'children': [
                  {
                    'title': 'Child',
                    'questions': [
                      {'type': 'fill_blank', 'content': '3 ___', 'answer': 'c'},
                    ],
                  },
                ],
              },
            ],
          ),
        );

        final outcome = await importer.import(
          package: parsed,
          contentHash: 'hash123',
          sourceName: 'bank.ezp',
        );

        expect(outcome.wasDuplicate, isFalse);
        expect(outcome.book.totalQuestions, 3);
        expect(outcome.book.totalNodes, 2);

        final nodes = await nodeRepo.getFlatNodes(outcome.book.id);
        expect(nodes.map((n) => n.id).toSet(), {'hash123/0', 'hash123/0/0'});

        final root = nodes.firstWhere((n) => n.id == 'hash123/0');
        final child = nodes.firstWhere((n) => n.id == 'hash123/0/0');
        expect(root.questionCount, 3); // includes descendant questions
        expect(child.questionCount, 1);

        final questions = await questionRepo.getQuestions(outcome.book.id);
        expect(questions.map((q) => q.content), ['1 ___', '2 ___', '3 ___']);
        final chapter = await questionRepo.getQuestionsByNode(root.id);
        expect(chapter.map((q) => q.content), ['1 ___', '2 ___', '3 ___']);
        expect(
          questions.every((q) => q.questionType == QuestionType.fillBlank),
          isTrue,
        );
      },
    );

    test(
      'keeps passage questions together in chapter and book order',
      () async {
        Map<String, String> item(int number) => {
          'type': 'fill_blank',
          'content': '$number ___',
          'answer': 'a',
        };

        final outcome = await importer.import(
          package: PackageValidator.parse(
            _package(
              nodes: [
                {
                  'title': 'First',
                  'questions': [
                    item(1),
                    {
                      'type': 'passage',
                      'content': 'Text',
                      'questions': [item(2), item(3)],
                    },
                    item(4),
                  ],
                },
                {
                  'title': 'Second',
                  'questions': [item(5), item(6)],
                },
              ],
            ),
          ),
          contentHash: 'bank',
          sourceName: 'bank.ezp',
        );

        final book = await questionRepo.getQuestions(outcome.book.id);
        final chapter = await questionRepo.getQuestionsByNode('bank/0');
        const first = ['1 ___', 'Text', '2 ___', '3 ___', '4 ___'];
        expect(book.map((q) => q.content), [...first, '5 ___', '6 ___']);
        expect(chapter.map((q) => q.content), first);
      },
    );

    test('is idempotent for the same content hash', () async {
      final parsed = PackageValidator.parse(_package());
      final first = await importer.import(
        package: parsed,
        contentHash: 'same',
        sourceName: 'a.ezp',
      );
      final second = await importer.import(
        package: parsed,
        contentHash: 'same',
        sourceName: 'a.ezp',
      );

      expect(first.wasDuplicate, isFalse);
      expect(second.wasDuplicate, isTrue);
      expect((await bookRepo.getBooks()).length, 1);
    });
  });
}
