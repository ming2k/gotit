import 'package:sqflite/sqflite.dart';

import '../database/app_database.dart';
import '../models/collection.dart';
import '../models/question.dart';
import 'question_repository.dart';

class CollectionRepository {
  final AppDatabase _db;
  final QuestionRepository _questionRepository;

  CollectionRepository([
    AppDatabase? db,
    QuestionRepository? questionRepository,
  ]) : _db = db ?? AppDatabase.instance,
       _questionRepository = questionRepository ?? QuestionRepository(db);

  Future<List<Collection>> getCollectionsByBook(int bookId) async {
    final db = await _db.database;
    final rows = await db.query(
      'collections',
      where: 'bookId = ?',
      whereArgs: [bookId],
      orderBy: 'sortOrder ASC, id ASC',
    );
    return rows.map((r) => Collection.fromMap(r)).toList();
  }

  Future<List<CollectionSummary>> getAllCollectionSummaries() async {
    final db = await _db.database;
    final rows = await db.rawQuery('''
      SELECT c.*, COUNT(ci.id) as itemCount
      FROM collections c
      LEFT JOIN collection_items ci ON c.id = ci.collectionId
      GROUP BY c.id
      ORDER BY c.sortOrder ASC, c.id DESC
    ''');

    return rows.map((r) {
      final collection = Collection.fromMap(r);
      final itemCount = (r['itemCount'] as int?) ?? 0;
      return CollectionSummary(collection: collection, itemCount: itemCount);
    }).toList();
  }

  Future<Collection?> getCollectionById(int id) async {
    final db = await _db.database;
    final rows = await db.query(
      'collections',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Collection.fromMap(rows.first);
  }

  Future<int> insertCollection(Collection collection) async {
    final db = await _db.database;
    return await db.insert('collections', collection.toMap());
  }

  Future<void> deleteCollection(int id) async {
    final db = await _db.database;
    await db.transaction((txn) async {
      await txn.delete(
        'collection_items',
        where: 'collectionId = ?',
        whereArgs: [id],
      );
      await txn.delete('collections', where: 'id = ?', whereArgs: [id]);
    });
  }

  Future<Set<int>> getQuestionCollectionIds(int questionId) async {
    final db = await _db.database;
    final rows = await db.query(
      'collection_items',
      columns: ['collectionId'],
      where: 'questionId = ?',
      whereArgs: [questionId],
    );
    return rows.map((r) => r['collectionId'] as int).toSet();
  }

  Future<void> addQuestionToCollection(int collectionId, int questionId) async {
    final db = await _db.database;
    final count = Sqflite.firstIntValue(
      await db.rawQuery(
        'SELECT COUNT(*) FROM collection_items WHERE collectionId = ? AND questionId = ?',
        [collectionId, questionId],
      ),
    );
    if ((count ?? 0) > 0) return;

    final nextPosition =
        Sqflite.firstIntValue(
          await db.rawQuery(
            'SELECT COALESCE(MAX(position), -1) + 1 FROM collection_items WHERE collectionId = ?',
            [collectionId],
          ),
        ) ??
        0;

    await db.insert('collection_items', {
      'collectionId': collectionId,
      'questionId': questionId,
      'position': nextPosition,
      'addedAt': DateTime.now().millisecondsSinceEpoch,
    });
  }

  Future<void> deleteCollectionItem(int collectionId, int questionId) async {
    final db = await _db.database;
    await db.delete(
      'collection_items',
      where: 'collectionId = ? AND questionId = ?',
      whereArgs: [collectionId, questionId],
    );
  }

  Future<void> toggleQuestionInCollection(
    int collectionId,
    int questionId,
    bool isIn,
  ) async {
    if (isIn) {
      await deleteCollectionItem(collectionId, questionId);
    } else {
      await addQuestionToCollection(collectionId, questionId);
    }
  }

  Future<List<Question>> getQuestionsByCollection(int collectionId) async {
    final db = await _db.database;
    final rows = await db.rawQuery(
      '''
      SELECT questionId FROM collection_items
      WHERE collectionId = ?
      ORDER BY position ASC, id ASC
    ''',
      [collectionId],
    );

    final ids = rows.map((r) => r['questionId'] as int).toList();
    if (ids.isEmpty) return [];
    return await _questionRepository.getQuestionsByIds(ids);
  }
}
