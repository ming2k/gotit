import 'package:sqflite/sqflite.dart';

import '../database/app_database.dart';
import '../models/node.dart';

class NodeRepository {
  final AppDatabase _db;

  NodeRepository([AppDatabase? db]) : _db = db ?? AppDatabase.instance;

  Future<List<Node>> getNodes(int bookId) async {
    final db = await _db.database;
    final rows = await db.query(
      'nodes',
      where: 'bookId = ?',
      whereArgs: [bookId],
      orderBy: 'sortOrder ASC, id ASC',
    );

    final flatNodes = rows.map((r) => Node.fromMap(r)).toList();
    return _buildTree(flatNodes);
  }

  Future<List<Node>> getFlatNodes(int bookId) async {
    final db = await _db.database;
    final rows = await db.query(
      'nodes',
      where: 'bookId = ?',
      whereArgs: [bookId],
      orderBy: 'sortOrder ASC, id ASC',
    );
    return rows.map((r) => Node.fromMap(r)).toList();
  }

  Future<Node?> getNodeById(String id) async {
    final db = await _db.database;
    final rows = await db.query(
      'nodes',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Node.fromMap(rows.first);
  }

  Future<void> insertNode(Node node) async {
    final db = await _db.database;
    await db.insert(
      'nodes',
      node.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> insertNodes(List<Node> nodes) async {
    final db = await _db.database;
    final batch = db.batch();
    for (final node in nodes) {
      batch.insert(
        'nodes',
        node.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  List<Node> _buildTree(List<Node> flatNodes) {
    final Map<String, List<Node>> childrenMap = {};
    final List<Node> roots = [];

    for (final node in flatNodes) {
      if (node.parentId == null || node.parentId!.isEmpty) {
        roots.add(node);
      } else {
        childrenMap.putIfAbsent(node.parentId!, () => []).add(node);
      }
    }

    Node attachChildren(Node current) {
      final children = childrenMap[current.id] ?? [];
      final populatedChildren = children.map(attachChildren).toList();
      return current.copyWith(children: populatedChildren);
    }

    return roots.map(attachChildren).toList();
  }
}
