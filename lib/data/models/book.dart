class Book {
  final int id;
  final String filename;
  final String? name;
  final String? description;
  final int totalQuestions;
  final int totalNodes;
  final int sortOrder;
  final String? icon;
  final int createdAt;
  final int updatedAt;

  const Book({
    required this.id,
    required this.filename,
    this.name,
    this.description,
    this.totalQuestions = 0,
    this.totalNodes = 0,
    this.sortOrder = 0,
    this.icon,
    required this.createdAt,
    required this.updatedAt,
  });

  String get displayName =>
      (name != null && name!.trim().isNotEmpty) ? name! : filename;

  Map<String, dynamic> toMap() {
    return {
      if (id > 0) 'id': id,
      'filename': filename,
      'name': name,
      'description': description,
      'totalQuestions': totalQuestions,
      'totalNodes': totalNodes,
      'sortOrder': sortOrder,
      'icon': icon,
      'createdAt': createdAt,
      'updatedAt': updatedAt,
    };
  }

  factory Book.fromMap(Map<String, dynamic> map) {
    return Book(
      id: map['id'] as int? ?? 0,
      filename: map['filename'] as String? ?? '',
      name: map['name'] as String?,
      description: map['description'] as String?,
      totalQuestions: map['totalQuestions'] as int? ?? 0,
      totalNodes: map['totalNodes'] as int? ?? 0,
      sortOrder: map['sortOrder'] as int? ?? 0,
      icon: map['icon'] as String?,
      createdAt: map['createdAt'] as int? ?? 0,
      updatedAt: map['updatedAt'] as int? ?? 0,
    );
  }

  Book copyWith({
    int? id,
    String? filename,
    String? name,
    String? description,
    int? totalQuestions,
    int? totalNodes,
    int? sortOrder,
    String? icon,
    int? createdAt,
    int? updatedAt,
  }) {
    return Book(
      id: id ?? this.id,
      filename: filename ?? this.filename,
      name: name ?? this.name,
      description: description ?? this.description,
      totalQuestions: totalQuestions ?? this.totalQuestions,
      totalNodes: totalNodes ?? this.totalNodes,
      sortOrder: sortOrder ?? this.sortOrder,
      icon: icon ?? this.icon,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
