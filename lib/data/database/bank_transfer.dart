import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../models/test_snapshot.dart';
import '../models/user_answer.dart';
import 'app_database.dart';
import 'round_storage.dart';

typedef _Row = Map<String, Object?>;

/// Copy between independent canonical libraries. The source is a snapshot
/// or a transaction supplied by the caller. No database files are attached.
abstract final class BankTransfer {
  static Future<int> copy({
    required DatabaseExecutor source,
    required Database target,
    required int bookId,
    bool replace = false,
  }) async {
    if (identical(source, target)) {
      throw ArgumentError('Expected separate databases');
    }
    const fields = [
      'contentHash',
      'sourceName',
      'name',
      'description',
      'totalQuestions',
      'totalNodes',
      'sortOrder',
      'createdAt',
      'updatedAt',
    ];
    final banks = await source.query(
      'books',
      columns: fields,
      where: 'id = ?',
      whereArgs: [bookId],
    );
    final bank = {for (final field in fields) field: banks.single[field]};
    final hash = bank['contentHash'] as String;
    if (!AppDatabase.validPackageId(hash)) {
      throw StateError('Invalid bank hash');
    }
    return target.transaction((txn) async {
      final matches = await txn.query(
        'books',
        columns: ['id'],
        where: 'contentHash = ?',
        whereArgs: [hash],
      );
      if (matches.isNotEmpty) {
        if (!replace) throw StateError('Question bank already exists');
        final oldId = matches.single['id'] as int;
        // Normal bank deletion retains submitted tests. Explicit replacement
        // removes only tests still attached to this instance of the bank.
        if (Sqflite.firstIntValue(await txn.rawQuery('PRAGMA foreign_keys')) !=
                1 ||
            !await RoundStorage.isConsistent(txn)) {
          throw StateError('Cannot safely replace this bank');
        }
        await _checkLinks(txn, oldId);
        await txn.delete(
          'study_sessions',
          where: 'bookId = ?',
          whereArgs: [oldId],
        );
        await txn.delete('books', where: 'id = ?', whereArgs: [oldId]);
      }
      await _checkLinks(source, bookId);
      final newId = await txn.insert('books', bank);
      await _Copy(source, txn, bookId, newId, hash).run();
      if ((await txn.rawQuery('PRAGMA foreign_key_check')).isNotEmpty ||
          !await RoundStorage.isConsistent(txn)) {
        throw StateError('Inconsistent bank after transfer');
      }
      return newId;
    });
  }

  // A foreign key alone does not prevent a delete cascade across banks.
  static Future<void> _checkLinks(DatabaseExecutor db, int bookId) async {
    const pairs = [
      ('nodes', 'parentId', 'nodes'),
      ('questions', 'parentId', 'questions'),
      ('questions', 'nodeId', 'nodes'),
      ('user_answers', 'questionId', 'questions'),
      ('starred_questions', 'questionId', 'questions'),
      ('answer_attempts', 'questionId', 'questions'),
      ('answer_attempts', 'roundId', 'practice_rounds'),
      ('practice_rounds', 'parentRoundId', 'practice_rounds'),
      ('practice_rounds', 'nodeId', 'nodes'),
      ('study_sessions', 'nodeId', 'nodes'),
    ];
    final checks = [
      for (final (table, key, parent) in pairs)
        'SELECT 1 FROM $table c JOIN $parent p ON p.id = c.$key '
            'WHERE c.bookId <> p.bookId AND (c.bookId = ?1 OR p.bookId = ?1)',
    ].join(' UNION ALL ');
    final bad = await db.rawQuery('$checks LIMIT 1', [bookId]);
    if (bad.isNotEmpty) throw StateError('Cross-bank relationship');
  }
}

class _Copy {
  _Copy(this.source, this.target, this.from, this.to, this.hash);

  final DatabaseExecutor source;
  final Transaction target;
  final int from;
  final int to;
  final String hash;

  final nodes = <String, String>{};
  final questions = <int, int>{};
  final rounds = <int, int>{};
  final attempts = <int, int>{};
  final chats = <int, int>{};

  static T _id<T extends Object>(Map<T, T> ids, Object? old) =>
      ids[old] ?? (throw StateError('Missing bank-local reference'));

  static T? _optional<T extends Object>(Map<T, T> ids, Object? old) =>
      old == null ? null : _id(ids, old);

  /// Projection names and predicates are constants from this file. Only values
  /// cross the boundary. Never build a target INSERT from source schema metadata.
  Stream<List<_Row>> _pages(
    String table,
    String fields, {
    String where = 'bookId = ?',
    List<Object?>? args,
  }) async* {
    const limit = 128;
    final columns = fields.split(' ');
    // Node IDs break ties when chapters have equal sort orders. Other tables
    // use rowid, which is the integer primary key on generated-ID tables.
    final key = table == 'nodes' ? 'id' : 'rowid';
    Object? cursor;
    while (true) {
      final rows = await source.rawQuery(
        'SELECT $key AS cursor, ${columns.join(',')} FROM $table '
        'WHERE ($where) ${cursor == null ? '' : 'AND $key > ?'} '
        'ORDER BY $key LIMIT $limit',
        [...?args, if (args == null) from, ?cursor],
      );
      if (rows.isEmpty) return;
      final next = rows.last['cursor'];
      if (next == null || next == cursor) {
        throw StateError('Invalid bank cursor');
      }
      cursor = next;
      yield [
        for (final row in rows) {for (final key in columns) key: row[key]},
      ];
      if (rows.length < limit) return;
    }
  }

  /// Preserve insertion order (including the tie-breaker for grading history)
  /// while letting SQLite allocate IDs above the destination's high-water mark.
  Future<void> _insert(
    String table,
    List<_Row> rows, {
    Map<int, int>? ids,
  }) async {
    final batch = target.batch();
    final oldIds = <int>[];
    for (final row in rows) {
      if (ids != null) oldIds.add(row.remove('id') as int);
      if (row.containsKey('bookId')) row['bookId'] = to;
      batch.insert(table, row);
    }
    final assigned = await batch.commit(noResult: ids == null);
    if (ids != null) {
      for (var i = 0; i < rows.length; i++) {
        ids[oldIds[i]] = assigned[i] as int;
      }
    }
  }

  /// Restore self-references only after every row has its new identity. Imported
  /// IDs need not follow tree order. Reject cyclic trees before publishing them.
  Future<void> _parents<T extends Object>(
    String table,
    String column,
    Map<T, T> ids,
    Map<T, T> parents,
  ) async {
    final visited = <T>{};
    var batch = target.batch();
    for (final child in parents.keys) {
      final path = <T>{};
      T? current = child;
      while (current != null && !visited.contains(current)) {
        if (!path.add(current)) throw StateError('Cyclic bank hierarchy');
        current = parents[current];
      }
      visited.addAll(path);
      batch.update(
        table,
        {column: _id(ids, parents[child])},
        where: 'id = ?',
        whereArgs: [_id(ids, child)],
      );
      if (batch.length == 128) {
        await batch.commit(noResult: true);
        batch = target.batch();
      }
    }
    if (batch.length > 0) await batch.commit(noResult: true);
  }

  Future<void> run() async {
    await _content();
    for (final (table, fields) in const [
      ('user_answers', 'bookId questionId response isCorrect answeredAt'),
      ('starred_questions', 'bookId questionId starredAt'),
    ]) {
      await for (final page in _pages(table, fields)) {
        for (final row in page) {
          row['questionId'] = _id(questions, row['questionId']);
        }
        await _insert(table, page);
      }
    }
    await _practice();
    await _chat();
    await _sessions();
  }

  Future<void> _content() async {
    final nodeParents = <String, String>{};
    await for (final page in _pages(
      'nodes',
      'id bookId parentId title questionCount sortOrder depth',
    )) {
      for (final row in page) {
        final id = row['id'] as String;
        final parent = row.remove('parentId') as String?;
        if (parent != null) nodeParents[id] = parent;
        final key = '@bank/$to/${nodes.length.toString().padLeft(12, '0')}';
        row['id'] = nodes[id] = key;
      }
      await _insert('nodes', page);
    }
    await _parents('nodes', 'parentId', nodes, nodeParents);

    final parents = <int, int>{};
    await for (final page in _pages(
      'questions',
      'id bookId nodeId parentId sortOrder content choices answer '
          'explanation questionType front back format',
    )) {
      for (final row in page) {
        row['nodeId'] = _optional(nodes, row['nodeId']);
        final parent = row.remove('parentId') as int?;
        if (parent != null) parents[row['id'] as int] = parent;
      }
      await _insert('questions', page, ids: questions);
    }
    await _parents('questions', 'parentId', questions, parents);
  }

  Future<void> _practice() async {
    final parents = <int, int>{};
    await for (final page in _pages(
      'practice_rounds',
      'id bookId scopeType selectedOrigin nodeId number '
          'parentRoundId status startedAt lastActiveAt endedAt currentIndex totalQuestions',
    )) {
      for (final row in page) {
        row['nodeId'] = _optional(nodes, row['nodeId']);
        final parent = row.remove('parentRoundId') as int?;
        if (parent != null) parents[row['id'] as int] = parent;
      }
      await _insert('practice_rounds', page, ids: rounds);
    }
    await _parents('practice_rounds', 'parentRoundId', rounds, parents);
    await for (final page in _pages(
      'answer_attempts',
      'id roundId bookId questionId response isCorrect answeredAt',
    )) {
      for (final row in page) {
        row['roundId'] = _optional(rounds, row['roundId']);
        row['questionId'] = _id(questions, row['questionId']);
      }
      await _insert('answer_attempts', page, ids: attempts);
    }
    await for (final page in _pages(
      'practice_round_items',
      'roundId questionId position previousAttemptId attemptId draft',
      where: 'roundId IN (SELECT id FROM practice_rounds WHERE bookId = ?)',
    )) {
      for (final row in page) {
        row['roundId'] = _id(rounds, row['roundId']);
        row['questionId'] = _id(questions, row['questionId']);
        row['attemptId'] = _optional(attempts, row['attemptId']);
        row['previousAttemptId'] = _optional(
          attempts,
          row['previousAttemptId'],
        );
      }
      await _insert('practice_round_items', page);
    }
  }

  Future<void> _chat() async {
    const linked = 'questionId IN (SELECT id FROM questions WHERE bookId = ?)';
    await for (final page in _pages(
      'ai_chat_sessions',
      'id questionId title createdAt lastScrollIndex '
          'lastScrollOffset lastScrollAtBottom',
      where: linked,
    )) {
      for (final row in page) {
        row['questionId'] = _id(questions, row['questionId']);
      }
      await _insert('ai_chat_sessions', page, ids: chats);
    }
    await for (final page in _pages(
      'ai_chat_history',
      'sessionId text isUser timestamp isInterrupted',
      where: 'sessionId IN (SELECT id FROM ai_chat_sessions WHERE $linked)',
    )) {
      for (final row in page) {
        row['sessionId'] = _id(chats, row['sessionId']);
      }
      await _insert('ai_chat_history', page);
    }
  }

  Future<void> _sessions() async {
    // Legacy submitted tests can have missing questions. Keep their positions
    // and answers, but never bind those old IDs to another bank's questions.
    final missing = <int, int>{};
    var sentinel =
        Sqflite.firstIntValue(
          await target.rawQuery('SELECT MIN(id) FROM questions WHERE id < 0'),
        ) ??
        0;
    int archivedId(int id) =>
        questions[id] ??
        missing.putIfAbsent(id, () {
          if (sentinel == -9223372036854775808) {
            throw StateError('No archive IDs left');
          }
          return --sentinel;
        });
    final staleNodes = <String, String>{};
    String? archiveNode(String? id) => id == null
        ? null
        : nodes[id] ??
              staleNodes.putIfAbsent(
                id,
                () => '@bank/$to/missing/${staleNodes.length}',
              );

    await for (final page in _pages(
      'study_sessions',
      'id bookId testBookName testPackageHash mode startTime '
          'lastActiveTime currentIndex totalQuestions isCompleted isActive answersJson elapsedSeconds nodeId',
    )) {
      final remaining = <int, Set<int>>{};
      final active = <int>{};
      for (final row in page) {
        final id = row['id'] as int;
        final isTest = row['mode'] == 'Test';
        final resumable = isTest && row['isActive'] == 1;
        if (resumable) active.add(id);
        final package = row['testPackageHash'];
        if (package != null && (!isTest || package != hash)) {
          throw StateError('Test references another package');
        }
        final node = row['nodeId'] as String?;
        row['nodeId'] = resumable ? _optional(nodes, node) : archiveNode(node);
        final raw = row['answersJson'] as String?;
        if (raw == null || raw.trim().isEmpty) {
          if (resumable) throw StateError('Missing active test paper');
          continue;
        }
        final values = jsonDecode(raw);
        final entries = TestSnapshot.decode(raw);
        if (values is! List ||
            entries.length != values.length ||
            values.any(
              (v) => v['responses'] != null && v['responses'] is! List,
            )) {
          throw StateError('Malformed session answers');
        }
        if (resumable &&
            (row['isCompleted'] != 0 ||
                (row['currentIndex'] as int) < 0 ||
                (row['currentIndex'] as int) >= entries.length ||
                (row['elapsedSeconds'] as int) < 0 ||
                entries.any(
                  (e) =>
                      e.isAnswered !=
                      e.responses.any((v) => v.trim().isNotEmpty),
                ))) {
          throw StateError('Unresumable test draft');
        }
        final ids = <int>[];
        final answers = <int, UserAnswer>{};
        for (final entry in entries) {
          final mapped = resumable
              ? _id(questions, entry.questionId)
              : archivedId(entry.questionId);
          ids.add(mapped);
          answers[mapped] = UserAnswer(
            questionId: mapped,
            bookId: to,
            responses: entry.responses,
            isCorrect: entry.isCorrect,
            answeredAt: row['lastActiveTime'] as int,
          );
        }
        if (ids.length != answers.length ||
            (resumable &&
                (ids.isEmpty || ids.length != row['totalQuestions']))) {
          throw StateError('Invalid test paper');
        }
        if (isTest) remaining[id] = ids.toSet();
        row['answersJson'] = TestSnapshot.encodeIds(ids, answers);
      }
      final sessions = <int, int>{};
      await _insert('study_sessions', page, ids: sessions);
      await for (final snapshots in _pages(
        'test_questions',
        'sessionId questionId payload',
        where: 'sessionId IN (${List.filled(sessions.length, '?').join(',')})',
        args: sessions.keys.toList(),
      )) {
        final inserts = <_Row>[];
        for (final row in snapshots) {
          final session = row['sessionId'] as int;
          final old = row['questionId'] as int;
          final payload =
              jsonDecode(row['payload'] as String) as Map<String, dynamic>;
          final mapped = archivedId(old);
          if (payload['id'] != old ||
              payload['bookId'] != from ||
              remaining[session]?.remove(mapped) != true) {
            throw StateError('Mismatched archived test question');
          }
          final parent = payload['parentId'] as int?;
          payload['id'] = mapped;
          payload['bookId'] = to;
          final node = payload['nodeId'] as String?;
          if (active.contains(session)) {
            payload['nodeId'] = _optional(nodes, node);
            payload['parentId'] = _optional(questions, parent);
          } else {
            payload['nodeId'] = archiveNode(node);
            payload['parentId'] = parent == null ? null : archivedId(parent);
          }
          inserts.add(
            TestSnapshot.questionRow(_id(sessions, session), payload),
          );
        }
        await _insert('test_questions', inserts);
      }
      if (active.any((id) => remaining[id]!.isNotEmpty)) {
        throw StateError('Incomplete active test paper');
      }
    }
  }
}
