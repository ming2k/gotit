import '../../data/database/app_database.dart';
import '../../data/models/book.dart';
import '../../data/models/node.dart';
import '../../data/models/question.dart';
import '../../data/models/question_choice.dart';
import '../../data/models/question_type.dart';

class BookImporter {
  final AppDatabase _db;
  static const int maxNodeDepth = 5;

  BookImporter([AppDatabase? db]) : _db = db ?? AppDatabase.instance;

  Future<String?> importData(
    Map<String, dynamic> data,
    String packageId, {
    void Function(double progress)? onProgress,
  }) async {
    try {
      final db = await _db.database;
      final bookName = data['name'] as String? ?? 'Imported';
      final nodesData = data['nodes'] as List?;
      final totalWork = (_countImportWork(nodesData) + 2).clamp(1, 999999);
      int completedWork = 0;

      void reportProgress([int steps = 1]) {
        completedWork += steps;
        onProgress?.call((completedWork / totalWork).clamp(0.0, 1.0));
      }

      await db.transaction((txn) async {
        final existing = await txn.query(
          'books',
          where: 'filename = ?',
          whereArgs: [packageId],
          limit: 1,
        );
        if (existing.isNotEmpty) {
          // Already imported, skip
          return;
        }

        final now = DateTime.now().millisecondsSinceEpoch;
        final book = Book(
          id: 0,
          filename: packageId,
          name: bookName,
          description: data['description'] as String?,
          createdAt: now,
          updatedAt: now,
        );
        final bookId = await txn.insert('books', book.toMap());
        reportProgress();

        int totalQuestions = 0;
        int totalNodes = 0;

        Future<void> importNodes(List nodes, String? parentId, int depth) async {
          if (depth > maxNodeDepth) {
            throw Exception('Maximum node depth ($maxNodeDepth) exceeded.');
          }

          for (int index = 0; index < nodes.length; index++) {
            final nodeRaw = nodes[index];
            if (nodeRaw is! Map) continue;
            final nodeMap = Map<String, dynamic>.from(nodeRaw);

            final nodeId = parentId == null
                ? '${packageId}_n${depth}_$index'
                : '${parentId}_$index';
            totalNodes++;

            final nodeEntity = Node(
              id: nodeId,
              bookId: bookId,
              parentId: parentId,
              title: nodeMap['title'] as String?,
              sortOrder: index,
              depth: depth,
            );
            await txn.insert('nodes', nodeEntity.toMap());
            reportProgress();

            final questionsData = nodeMap['questions'] as List?;
            if (questionsData != null) {
              for (final qRaw in questionsData) {
                if (qRaw is! Map) continue;
                final qMap = Map<String, dynamic>.from(qRaw);
                final subQuestionsData = qMap.remove('sub_questions') as List?;

                final parentEntity = _parseQuestion(qMap, bookId, nodeId);
                final parentQuestionId =
                    await txn.insert('questions', parentEntity.toMap());
                totalQuestions++;
                reportProgress();

                if (subQuestionsData != null) {
                  for (final sqRaw in subQuestionsData) {
                    if (sqRaw is! Map) continue;
                    totalQuestions++;
                    final sqMap = Map<String, dynamic>.from(sqRaw);
                    final subEntity = _parseQuestion(
                      sqMap,
                      bookId,
                      nodeId,
                      parentId: parentQuestionId,
                    );
                    await txn.insert('questions', subEntity.toMap());
                    reportProgress();
                  }
                }
              }
            }

            final childrenData = nodeMap['children'] as List?;
            if (childrenData != null) {
              await importNodes(childrenData, nodeId, depth + 1);
            }
          }
        }

        if (nodesData != null) {
          await importNodes(nodesData, null, 0);
        }

        await txn.update(
          'books',
          {
            'totalQuestions': totalQuestions,
            'totalNodes': totalNodes,
          },
          where: 'id = ?',
          whereArgs: [bookId],
        );
        reportProgress();
      });

      return null;
    } catch (e) {
      return e.toString();
    }
  }

  int _countImportWork(List? nodes) {
    if (nodes == null) return 0;
    int count = 0;

    void scan(List list) {
      for (final n in list) {
        if (n is! Map) continue;
        count++;
        final questions = n['questions'] as List?;
        if (questions != null) {
          for (final q in questions) {
            if (q is! Map) continue;
            count++;
            final sub = q['sub_questions'] as List?;
            if (sub != null) count += sub.length;
          }
        }
        final children = n['children'] as List?;
        if (children != null) scan(children);
      }
    }

    scan(nodes);
    return count;
  }

  Question _parseQuestion(
    Map<String, dynamic> map,
    int bookId,
    String nodeId, {
    int? parentId,
  }) {
    List<QuestionChoice> choices = [];
    final choicesData = map['choices'];
    if (choicesData is List) {
      for (final c in choicesData) {
        if (c is Map) {
          final cMap = Map<String, dynamic>.from(c);
          final key = (cMap['key'] as String?) ?? '';
          final content = (cMap['content'] as String?) ??
              (cMap['html'] as String?) ??
              (cMap['text'] as String?) ??
              '';
          final format = (cMap['format'] as String?) ?? 'markdown';
          choices.add(QuestionChoice(key: key, content: content, format: format));
        }
      }
    }

    final rawAnswer = map['answer'];
    final String parsedAnswer;
    if (rawAnswer is List) {
      parsedAnswer = rawAnswer.map((e) => e.toString().trim()).join(';');
    } else if (rawAnswer != null) {
      parsedAnswer = rawAnswer.toString().trim();
    } else {
      parsedAnswer = '';
    }

    return Question(
      id: 0,
      bookId: bookId,
      nodeId: nodeId,
      parentId: parentId,
      content: map['content'] as String? ?? '',
      choices: choices,
      answer: parsedAnswer,
      explanation: map['explanation'] as String? ?? '',
      questionType: QuestionType.fromProtocol(map['question_type'] as String?),
      frontTemplate: map['front_template'] as String?,
      backTemplate: map['back_template'] as String?,
      format: map['format'] as String? ?? 'markdown',
    );
  }
}
