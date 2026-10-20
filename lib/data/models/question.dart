import 'dart:convert';
import 'question_choice.dart';
import 'question_type.dart';

enum QuestionStatus {
  unanswered,
  correct,
  wrong,
  marked,
}

class Question {
  final int id;
  final int bookId;
  final String nodeId;
  final int? parentId;
  final String content;
  final List<QuestionChoice> choices;
  final String answer;
  final String explanation;
  final QuestionType questionType;
  final String? frontTemplate;
  final String? backTemplate;
  final String? parentContent;
  final List<Question>? subQuestions;
  final String format;

  const Question({
    this.id = 0,
    required this.bookId,
    this.nodeId = '',
    this.parentId,
    this.content = '',
    this.choices = const [],
    this.answer = '',
    this.explanation = '',
    this.questionType = QuestionType.multipleChoice,
    this.frontTemplate,
    this.backTemplate,
    this.parentContent,
    this.subQuestions,
    this.format = 'markdown',
  });

  bool get isPassage => questionType == QuestionType.passage;
  bool get isAnswerable => questionType != QuestionType.passage;
  bool get isChoiceBased =>
      isAnswerable &&
      (questionType == QuestionType.multipleChoice ||
          questionType == QuestionType.trueFalse ||
          choices.isNotEmpty);

  bool get needsAnswerReveal => isAnswerable && choices.isEmpty;

  String get displayFront =>
      (frontTemplate != null && frontTemplate!.trim().isNotEmpty)
          ? frontTemplate!
          : content;

  String get displayBack {
    if (backTemplate != null && backTemplate!.trim().isNotEmpty) {
      return backTemplate!;
    }
    if (explanation.trim().isEmpty) {
      return answer;
    }
    return '$answer\n\n$explanation';
  }

  String getChoiceContent(String key) {
    for (final c in choices) {
      if (c.key == key) return c.content;
    }
    return '';
  }

  Map<String, dynamic> toMap() {
    return {
      if (id > 0) 'id': id,
      'bookId': bookId,
      'nodeId': nodeId.trim().isEmpty ? null : nodeId,
      'parentId': (parentId != null && parentId! > 0) ? parentId : null,
      'content': content,
      'choices': jsonEncode(choices.map((c) => c.toMap()).toList()),
      'answer': answer,
      'explanation': explanation,
      'questionType': questionType.protocolValue,
      'frontTemplate': frontTemplate,
      'backTemplate': backTemplate,
      'format': format,
    };
  }

  factory Question.fromMap(
    Map<String, dynamic> map, {
    String? parentContent,
    List<Question>? subQuestions,
  }) {
    List<QuestionChoice> parsedChoices = [];
    final choicesRaw = map['choices'];
    if (choicesRaw is String && choicesRaw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(choicesRaw);
        if (decoded is List) {
          parsedChoices = decoded
              .map((item) =>
                  QuestionChoice.fromMap(Map<String, dynamic>.from(item as Map)))
              .toList();
        }
      } catch (_) {}
    } else if (choicesRaw is List) {
      parsedChoices = choicesRaw
          .map((item) =>
              QuestionChoice.fromMap(Map<String, dynamic>.from(item as Map)))
          .toList();
    }

    return Question(
      id: map['id'] as int? ?? 0,
      bookId: map['bookId'] as int? ?? 0,
      nodeId: map['nodeId'] as String? ?? '',
      parentId: map['parentId'] as int?,
      content: map['content'] as String? ?? '',
      choices: parsedChoices,
      answer: map['answer'] as String? ?? '',
      explanation: map['explanation'] as String? ?? '',
      questionType: QuestionType.fromProtocol(map['questionType'] as String?),
      frontTemplate: map['frontTemplate'] as String?,
      backTemplate: map['backTemplate'] as String?,
      parentContent: parentContent,
      subQuestions: subQuestions,
      format: map['format'] as String? ?? 'markdown',
    );
  }

  Question copyWith({
    int? id,
    int? bookId,
    String? nodeId,
    int? parentId,
    String? content,
    List<QuestionChoice>? choices,
    String? answer,
    String? explanation,
    QuestionType? questionType,
    String? frontTemplate,
    String? backTemplate,
    String? parentContent,
    List<Question>? subQuestions,
    String? format,
  }) {
    return Question(
      id: id ?? this.id,
      bookId: bookId ?? this.bookId,
      nodeId: nodeId ?? this.nodeId,
      parentId: parentId ?? this.parentId,
      content: content ?? this.content,
      choices: choices ?? this.choices,
      answer: answer ?? this.answer,
      explanation: explanation ?? this.explanation,
      questionType: questionType ?? this.questionType,
      frontTemplate: frontTemplate ?? this.frontTemplate,
      backTemplate: backTemplate ?? this.backTemplate,
      parentContent: parentContent ?? this.parentContent,
      subQuestions: subQuestions ?? this.subQuestions,
      format: format ?? this.format,
    );
  }
}
