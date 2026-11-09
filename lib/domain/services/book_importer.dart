import '../../data/database/app_database.dart';
import '../../data/models/book.dart';
import '../../data/models/node.dart';
import '../../data/models/question.dart';
import '../import/parsed_package.dart';

/// Result of persisting a parsed package.
class ImportOutcome {
  final Book book;

  /// True when a book with the same content hash already existed, so nothing
  /// was written (import is idempotent).
  final bool wasDuplicate;

  const ImportOutcome(this.book, this.wasDuplicate);
}

/// Persists a validated [ParsedPackage] into a single book.
///
/// All inserts happen inside one transaction: either the whole bank lands or
/// nothing does. Node ids are deterministic (`<contentHash>/<indexPath>`),
/// question order is explicit (`sortOrder`), and each node caches the number of
/// answerable questions in its subtree.
class BookImporter {
  final AppDatabase _db;

  BookImporter([AppDatabase? db]) : _db = db ?? AppDatabase.instance;

  Future<ImportOutcome> import({
    required ParsedPackage package,
    required String contentHash,
    required String sourceName,
  }) async {
    final db = await _db.database;

    return await db.transaction((txn) async {
      final existing = await txn.query(
        'books',
        where: 'contentHash = ?',
        whereArgs: [contentHash],
        limit: 1,
      );
      if (existing.isNotEmpty) {
        return ImportOutcome(Book.fromMap(existing.first), true);
      }

      final now = DateTime.now().millisecondsSinceEpoch;
      final bookId = await txn.insert(
        'books',
        Book(
          id: 0,
          contentHash: contentHash,
          sourceName: sourceName,
          name: package.name,
          description: package.description,
          totalQuestions: package.totalQuestions,
          totalNodes: package.totalNodes,
          createdAt: now,
          updatedAt: now,
        ).toMap(),
      );

      Future<void> insertQuestion(
        ParsedQuestion parsed,
        String nodeId,
        int? parentId,
        int sortOrder,
      ) async {
        final questionId = await txn.insert(
          'questions',
          Question(
            bookId: bookId,
            nodeId: nodeId,
            parentId: parentId,
            sortOrder: sortOrder,
            content: parsed.content,
            choices: parsed.choices,
            answer: parsed.answer,
            explanation: parsed.explanation,
            questionType: parsed.type,
            front: parsed.front,
            back: parsed.back,
            format: parsed.format,
          ).toMap(),
        );
        for (var i = 0; i < parsed.children.length; i++) {
          await insertQuestion(parsed.children[i], nodeId, questionId, i);
        }
      }

      Future<void> insertNodes(
        List<ParsedNode> nodes,
        String? parentId,
        String pathPrefix,
        int depth,
      ) async {
        for (var i = 0; i < nodes.length; i++) {
          final node = nodes[i];
          final indexPath = pathPrefix.isEmpty ? '$i' : '$pathPrefix/$i';
          final nodeId = '$contentHash/$indexPath';

          await txn.insert(
            'nodes',
            Node(
              id: nodeId,
              bookId: bookId,
              parentId: parentId,
              title: node.title,
              questionCount: node.answerableQuestionCount,
              sortOrder: i,
              depth: depth,
            ).toMap(),
          );

          for (var j = 0; j < node.questions.length; j++) {
            await insertQuestion(node.questions[j], nodeId, null, j);
          }

          await insertNodes(node.children, nodeId, indexPath, depth + 1);
        }
      }

      await insertNodes(package.nodes, null, '', 0);

      final book = Book(
        id: bookId,
        contentHash: contentHash,
        sourceName: sourceName,
        name: package.name,
        description: package.description,
        totalQuestions: package.totalQuestions,
        totalNodes: package.totalNodes,
        createdAt: now,
        updatedAt: now,
      );
      return ImportOutcome(book, false);
    });
  }
}
