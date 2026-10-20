class QuestionChoice {
  final String key;
  final String content;
  final String format;

  const QuestionChoice({
    required this.key,
    required this.content,
    this.format = 'markdown',
  });

  Map<String, dynamic> toMap() {
    return {
      'key': key,
      'content': content,
      'format': format,
    };
  }

  factory QuestionChoice.fromMap(Map<String, dynamic> map) {
    return QuestionChoice(
      key: map['key'] as String? ?? '',
      content: map['content'] as String? ?? '',
      format: map['format'] as String? ?? 'markdown',
    );
  }
}
