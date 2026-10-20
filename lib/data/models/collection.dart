enum CollectionKind {
  custom,
  smart;

  static CollectionKind fromName(String? name) {
    if (name == null || name.isEmpty) return CollectionKind.custom;
    for (final k in CollectionKind.values) {
      if (k.name.toLowerCase() == name.toLowerCase()) return k;
    }
    return CollectionKind.custom;
  }
}

enum CollectionBehavior {
  manual,
  smartFilter;

  static CollectionBehavior fromName(String? name) {
    if (name == null || name.isEmpty) return CollectionBehavior.manual;
    for (final b in CollectionBehavior.values) {
      if (b.name.toLowerCase() == name.toLowerCase()) return b;
    }
    return CollectionBehavior.manual;
  }
}

class Collection {
  final int id;
  final int bookId;
  final CollectionKind kind;
  final CollectionBehavior behavior;
  final String name;
  final String? description;
  final String? config;
  final int sortOrder;
  final int createdAt;
  final int? updatedAt;

  const Collection({
    this.id = 0,
    required this.bookId,
    this.kind = CollectionKind.custom,
    this.behavior = CollectionBehavior.manual,
    required this.name,
    this.description,
    this.config,
    this.sortOrder = 0,
    required this.createdAt,
    this.updatedAt,
  });

  bool get isSmart => kind == CollectionKind.smart;

  Map<String, dynamic> toMap() {
    return {
      if (id > 0) 'id': id,
      'bookId': bookId,
      'kind': kind.name.toLowerCase(),
      'behavior': behavior.name.toLowerCase(),
      'name': name,
      'description': description,
      'config': config,
      'sortOrder': sortOrder,
      'createdAt': createdAt,
      'updatedAt': updatedAt,
    };
  }

  factory Collection.fromMap(Map<String, dynamic> map) {
    return Collection(
      id: map['id'] as int? ?? 0,
      bookId: map['bookId'] as int? ?? 0,
      kind: CollectionKind.fromName(map['kind'] as String?),
      behavior: CollectionBehavior.fromName(map['behavior'] as String?),
      name: map['name'] as String? ?? '',
      description: map['description'] as String?,
      config: map['config'] as String?,
      sortOrder: map['sortOrder'] as int? ?? 0,
      createdAt: map['createdAt'] as int? ?? 0,
      updatedAt: map['updatedAt'] as int?,
    );
  }

  Collection copyWith({
    int? id,
    int? bookId,
    CollectionKind? kind,
    CollectionBehavior? behavior,
    String? name,
    String? description,
    String? config,
    int? sortOrder,
    int? createdAt,
    int? updatedAt,
  }) {
    return Collection(
      id: id ?? this.id,
      bookId: bookId ?? this.bookId,
      kind: kind ?? this.kind,
      behavior: behavior ?? this.behavior,
      name: name ?? this.name,
      description: description ?? this.description,
      config: config ?? this.config,
      sortOrder: sortOrder ?? this.sortOrder,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

class CollectionSummary {
  final Collection collection;
  final int itemCount;

  const CollectionSummary({
    required this.collection,
    required this.itemCount,
  });
}

class CollectionItem {
  final int id;
  final int collectionId;
  final int questionId;
  final int position;
  final int addedAt;

  const CollectionItem({
    this.id = 0,
    required this.collectionId,
    required this.questionId,
    this.position = 0,
    required this.addedAt,
  });

  Map<String, dynamic> toMap() {
    return {
      if (id > 0) 'id': id,
      'collectionId': collectionId,
      'questionId': questionId,
      'position': position,
      'addedAt': addedAt,
    };
  }

  factory CollectionItem.fromMap(Map<String, dynamic> map) {
    return CollectionItem(
      id: map['id'] as int? ?? 0,
      collectionId: map['collectionId'] as int? ?? 0,
      questionId: map['questionId'] as int? ?? 0,
      position: map['position'] as int? ?? 0,
      addedAt: map['addedAt'] as int? ?? 0,
    );
  }
}
