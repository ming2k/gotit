import 'dart:io';

import 'package:ezp/ezp.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../../core/utils/question_markdown.dart';
import '../../data/database/app_database.dart';
import '../../data/models/question.dart';
import '../../data/models/test_snapshot.dart';

/// Keep filenames, question text and package identities out of diagnostics.
class BackupAssetException implements Exception {
  const BackupAssetException();

  String get message => 'A required package image is missing or empty.';

  @override
  String toString() => message;
}

/// Checks the specific snapshot being exported or restored. A package with
/// no local image references does not need a directory at all.
abstract final class BackupAssetValidator {
  static Future<void> validate(DatabaseExecutor db, Directory packagesRoot) =>
      _validate(db, _Files(packagesRoot).check);

  /// Check actual ZIP entry names and byte lengths. The live package can
  /// change independently of the SQLite snapshot during a long export.
  static Future<void> validatePacked(
    DatabaseExecutor db,
    Map<String, int> packed,
  ) => _validate(db, (hash, name) async {
    if ((packed['packages/$hash/$name'] ?? 0) <= 0) {
      throw const BackupAssetException();
    }
  });

  static Future<void> _validate(
    DatabaseExecutor db,
    Future<void> Function(String hash, String name) check,
  ) async {
    await _scan(db, check, archived: false);
    // A submitted test can outlive its source bank. Read the frozen question
    // and passage, including when the same bank has since been reimported.
    await _scan(db, check, archived: true);
  }

  static Future<void> _scan(
    DatabaseExecutor db,
    Future<void> Function(String hash, String name) check, {
    required bool archived,
  }) async {
    const limit = 64;
    final source = archived
        ? '''
          SELECT q.rowid AS cursor, q.payload, s.testPackageHash AS hash
          FROM test_questions q LEFT JOIN study_sessions s ON q.sessionId = s.id
          '''
        : '''
          SELECT q.rowid AS cursor, b.contentHash AS hash, q.content,
                 q.choices, q.answer, q.explanation, q.questionType, q.front, q.back
          FROM questions q LEFT JOIN books b ON q.bookId = b.id
          ''';
    int? cursor;
    while (true) {
      final rows = await db.rawQuery(
        "$source ${cursor == null ? '' : 'WHERE q.rowid > ?'} ORDER BY q.rowid LIMIT $limit",
        [?cursor],
      );
      for (final row in rows) {
        cursor = row['cursor'] as int;
        // The Markdown image opener starts with '!'. Also allow its escaped
        // JSON form inside serialized choices and archived papers.
        if (!row.values.any(
          (value) =>
              value is String &&
              (value.contains('!') || value.contains(r'\u0021')),
        )) {
          continue;
        }
        final question = archived
            ? TestSnapshot.decodeQuestion(row['payload'] as String)
            : Question.fromMap(row);
        for (final text in _markdown(question)) {
          for (final name in QuestionMarkdown.localImages(text)) {
            final hash = row['hash'];
            if (hash is! String || !AppDatabase.validPackageId(hash)) {
              throw const BackupAssetException();
            }
            await check(hash, name);
          }
        }
      }
      if (rows.length < limit) return;
    }
  }

  static Iterable<String> _markdown(Question question) sync* {
    yield question.displayStem;
    if (question.displayPassage case final passage?) yield passage;
    yield question.explanation;
    for (final choice in question.choices) {
      yield choice.content;
    }
    if (question.questionType == QuestionType.flashcard) {
      yield question.displayFront;
      yield question.displayBack;
    }
  }
}

final class _Files {
  _Files(this._root);

  final Directory _root;
  final _files = <String>{};
  final _directories = <String>{};

  Future<void> check(String hash, String name) async {
    final path = p.join(_root.path, hash, name);
    if (_files.contains(path)) return;
    if (_files.length + _directories.length >= 512) {
      _files.clear();
      _directories.clear();
    }
    try {
      // The exporter walks real files only. A symlink anywhere below the
      // package root would otherwise validate but disappear from the ZIP.
      var directory = _root.path;
      for (final part in [hash, ...p.posix.split(p.posix.dirname(name))]) {
        directory = p.join(directory, part);
        if (!_directories.add(directory)) continue;
        if (await FileSystemEntity.type(directory, followLinks: false) !=
            FileSystemEntityType.directory) {
          throw const BackupAssetException();
        }
      }
      if (await FileSystemEntity.type(path, followLinks: false) !=
              FileSystemEntityType.file ||
          await File(path).length() == 0) {
        throw const BackupAssetException();
      }
      _files.add(path);
    } on FileSystemException {
      throw const BackupAssetException();
    }
  }
}
