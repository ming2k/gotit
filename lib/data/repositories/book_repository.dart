import '../database/app_database.dart';
import '../models/book.dart';

class BookRepository {
  final AppDatabase _db;

  BookRepository(this._db);

  Future<Set<String>> referencedPackages() async =>
      AppDatabase.referencedPackages(await _db.database);

  Future<bool> referencesPackage(String hash) async {
    final db = await _db.database;
    final rows = await db.rawQuery(
      '''
      SELECT 1 FROM books WHERE contentHash = ?
      UNION ALL SELECT 1 FROM study_sessions WHERE testPackageHash = ?
      LIMIT 1
    ''',
      [hash, hash],
    );
    return rows.isNotEmpty;
  }

  Future<List<Book>> getBooks({String query = ''}) async {
    final db = await _db.database;
    final trimmed = query.trim();

    String sql = '''
      SELECT b.* FROM books b
      LEFT JOIN (
        SELECT bookId, MAX(lastActiveTime) as lastActiveTime
        FROM study_sessions
        GROUP BY bookId
      ) s ON b.id = s.bookId
    ''';

    List<dynamic> args = [];
    if (trimmed.isNotEmpty) {
      sql += ' WHERE (b.name LIKE ? OR b.sourceName LIKE ?)';
      final pattern = '%$trimmed%';
      args.addAll([pattern, pattern]);
    }

    sql += '''
      ORDER BY COALESCE(s.lastActiveTime, b.updatedAt, b.createdAt, 0) DESC,
               b.sortOrder ASC,
               b.id DESC
    ''';

    final rows = await db.rawQuery(sql, args);
    return rows.map((r) => Book.fromMap(r)).toList();
  }

  Future<Book?> getBookById(int id) async {
    final db = await _db.database;
    final rows = await db.query(
      'books',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Book.fromMap(rows.first);
  }

  Future<Book?> getBookByContentHash(String contentHash) async {
    final db = await _db.database;
    final rows = await db.query(
      'books',
      where: 'contentHash = ?',
      whereArgs: [contentHash],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Book.fromMap(rows.first);
  }

  Future<int> insertBook(Book book) async {
    final db = await _db.database;
    return await db.insert('books', book.toMap());
  }

  Future<int> updateBook(Book book) async {
    final db = await _db.database;
    return await db.update(
      'books',
      book.toMap(),
      where: 'id = ?',
      whereArgs: [book.id],
    );
  }

  Future<int> updateBookSortOrder(int id, int sortOrder) async {
    final db = await _db.database;
    return await db.update(
      'books',
      {
        'sortOrder': sortOrder,
        'updatedAt': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> deleteBook(int id) async {
    final db = await _db.database;
    return await db.delete('books', where: 'id = ?', whereArgs: [id]);
  }
}
