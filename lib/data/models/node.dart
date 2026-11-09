class Node {
  final String id;
  final int bookId;
  final String? parentId;
  final String? title;
  final int questionCount;
  final int sortOrder;
  final int depth;
  final List<Node> children;

  const Node({
    required this.id,
    required this.bookId,
    this.parentId,
    this.title,
    this.questionCount = 0,
    this.sortOrder = 0,
    this.depth = 0,
    this.children = const [],
  });

  String get displayTitle =>
      (title != null && title!.trim().isNotEmpty) ? title! : 'Untitled Node';

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'bookId': bookId,
      'parentId': (parentId != null && parentId!.trim().isNotEmpty)
          ? parentId
          : null,
      'title': title,
      'questionCount': questionCount,
      'sortOrder': sortOrder,
      'depth': depth,
    };
  }

  factory Node.fromMap(
    Map<String, dynamic> map, {
    List<Node> children = const [],
  }) {
    return Node(
      id: map['id'] as String? ?? '',
      bookId: map['bookId'] as int? ?? 0,
      parentId: map['parentId'] as String?,
      title: map['title'] as String?,
      questionCount: map['questionCount'] as int? ?? 0,
      sortOrder: map['sortOrder'] as int? ?? 0,
      depth: map['depth'] as int? ?? 0,
      children: children,
    );
  }

  Node copyWith({
    String? id,
    int? bookId,
    String? parentId,
    String? title,
    int? questionCount,
    int? sortOrder,
    int? depth,
    List<Node>? children,
  }) {
    return Node(
      id: id ?? this.id,
      bookId: bookId ?? this.bookId,
      parentId: parentId ?? this.parentId,
      title: title ?? this.title,
      questionCount: questionCount ?? this.questionCount,
      sortOrder: sortOrder ?? this.sortOrder,
      depth: depth ?? this.depth,
      children: children ?? this.children,
    );
  }
}
