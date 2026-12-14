/// Question kinds defined by the `.ezp` format.
///
/// [protocolValue] is the exact string used in `data.json`.
enum QuestionType {
  /// Single- or multi-select choice question (`answer` lists choice keys).
  multipleChoice('multiple_choice'),

  /// Two-choice judgement question with exactly one answer key.
  trueFalse('true_false'),

  /// Free-text question with exactly one expected answer.
  fillBlank('fill_blank'),

  /// Inline-blank question; answers are the `{{...}}` markers in `content`.
  cloze('cloze'),

  /// Self-graded card with a `front` and a `back`.
  flashcard('flashcard'),

  /// Reading passage that groups nested answerable `questions`.
  passage('passage'),

  /// Any value this implementation does not recognise. Never valid in a
  /// package; kept so readers can degrade gracefully on stored data.
  unknown('unknown');

  /// The wire value written in `data.json`.
  final String protocolValue;

  const QuestionType(this.protocolValue);

  /// Every type an author may write (excludes [unknown]).
  static List<QuestionType> get authorable =>
      values.where((type) => type != unknown).toList(growable: false);

  /// Resolves a wire value case-insensitively.
  ///
  /// A missing or empty value resolves to [multipleChoice] for stored rows that
  /// predate the field; an unrecognised value resolves to [unknown].
  static QuestionType fromProtocol(String? value) {
    if (value == null || value.isEmpty) return QuestionType.multipleChoice;
    for (final type in QuestionType.values) {
      if (type.protocolValue.toLowerCase() == value.toLowerCase()) {
        return type;
      }
    }
    return QuestionType.unknown;
  }
}
