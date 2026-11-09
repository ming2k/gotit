class Book {
  final int id;

  /// SHA-256 of the source `.ezp` archive. Serves as the book's stable identity
  /// and the name of its on-disk asset directory.
  final String contentHash;

  /// Original file name (e.g. `biology.ezp`), used as a display fallback.
  final String sourceName;

  final String? name;
  final String? description;
  final int totalQuestions;
  final int totalNodes;
  final int sortOrder;
  final int createdAt;
  final int updatedAt;

  const Book({
    required this.id,
    required this.contentHash,
    required this.sourceName,
    this.name,
    this.description,
    this.totalQuestions = 0,
    this.totalNodes = 0,
    this.sortOrder = 0,
    required this.createdAt,
    required this.updatedAt,
  });

  String get displayName =>
      (name != null && name!.trim().isNotEmpty) ? name! : sourceName;

  /// Directory name of this book's extracted assets under `packages/`.
  String get packageId => contentHash;

  Map<String, dynamic> toMap() {
    return {
      if (id > 0) 'id': id,
      'contentHash': contentHash,
      'sourceName': sourceName,
      'name': name,
      'description': description,
      'totalQuestions': totalQuestions,
      'totalNodes': totalNodes,
      'sortOrder': sortOrder,
      'createdAt': createdAt,
      'updatedAt': updatedAt,
    };
  }

  factory Book.fromMap(Map<String, dynamic> map) {
    return Book(
      id: map['id'] as int? ?? 0,
      contentHash: map['contentHash'] as String? ?? '',
      sourceName: map['sourceName'] as String? ?? '',
      name: map['name'] as String?,
      description: map['description'] as String?,
      totalQuestions: map['totalQuestions'] as int? ?? 0,
      totalNodes: map['totalNodes'] as int? ?? 0,
      sortOrder: map['sortOrder'] as int? ?? 0,
      createdAt: map['createdAt'] as int? ?? 0,
      updatedAt: map['updatedAt'] as int? ?? 0,
    );
  }

  Book copyWith({
    int? id,
    String? contentHash,
    String? sourceName,
    String? name,
    String? description,
    int? totalQuestions,
    int? totalNodes,
    int? sortOrder,
    int? createdAt,
    int? updatedAt,
  }) {
    return Book(
      id: id ?? this.id,
      contentHash: contentHash ?? this.contentHash,
      sourceName: sourceName ?? this.sourceName,
      name: name ?? this.name,
      description: description ?? this.description,
      totalQuestions: totalQuestions ?? this.totalQuestions,
      totalNodes: totalNodes ?? this.totalNodes,
      sortOrder: sortOrder ?? this.sortOrder,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
