import '../spec.dart';

/// One selectable option of a choice-based question.
final class QuestionChoice {
  /// Identifier referenced by the question's `answer` (for example `A`).
  final String key;

  /// Option text in [format].
  final String content;

  /// Content format, `markdown` unless the author states otherwise.
  final String format;

  /// Creates a choice.
  const QuestionChoice({
    required this.key,
    required this.content,
    this.format = EzpSpec.defaultContentFormat,
  });

  /// Serialises to the `data.json` / storage representation.
  Map<String, dynamic> toMap() {
    return {'key': key, 'content': content, 'format': format};
  }

  /// Reads a stored choice, tolerating missing fields.
  factory QuestionChoice.fromMap(Map<String, dynamic> map) {
    return QuestionChoice(
      key: map['key'] as String? ?? '',
      content: map['content'] as String? ?? '',
      format: map['format'] as String? ?? EzpSpec.defaultContentFormat,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is QuestionChoice &&
      other.key == key &&
      other.content == content &&
      other.format == format;

  @override
  int get hashCode => Object.hash(key, content, format);

  @override
  String toString() => 'QuestionChoice($key: $content)';
}
