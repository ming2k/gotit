enum QuestionType {
  multipleChoice('multiple_choice'),
  trueFalse('true_false'),
  fillBlank('fill_blank'),
  cloze('cloze'),
  flashcard('flashcard'),
  passage('passage'),
  unknown('unknown');

  final String protocolValue;
  const QuestionType(this.protocolValue);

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
