import 'dart:convert';

import 'package:ezp/ezp.dart';

enum QuestionStatus { unanswered, correct, wrong, starred }

class Question {
  final int id;
  final int bookId;
  final String nodeId;
  final int? parentId;
  final int sortOrder;
  final String content;
  final List<QuestionChoice> choices;

  /// Canonical answers, ordered. A single-answer question has exactly one
  /// element; multi-select and cloze questions have several.
  final List<String> answer;
  final String explanation;
  final QuestionType questionType;
  final String? front;
  final String? back;
  final String? parentContent;
  final String format;

  const Question({
    this.id = 0,
    required this.bookId,
    this.nodeId = '',
    this.parentId,
    this.sortOrder = 0,
    this.content = '',
    this.choices = const [],
    this.answer = const [],
    this.explanation = '',
    this.questionType = QuestionType.multipleChoice,
    this.front,
    this.back,
    this.parentContent,
    this.format = 'markdown',
  });

  // Fullwidth lines cannot become Markdown emphasis or horizontal rules.
  static String _renderSlots(String text) =>
      text.replaceAll(EzpSpec.blankMarker, '＿＿＿＿');

  String get displayStem => questionType == QuestionType.cloze
      ? ClozeTemplate.parse(content).stemMarkdown
      : _renderSlots(content);

  String? get displayPassage =>
      parentContent == null ? null : _renderSlots(parentContent!);

  bool get isPassage => questionType == QuestionType.passage;
  bool get isAnswerable => questionType != QuestionType.passage;
  bool get hasAnswer => answer.isNotEmpty;
  bool get isChoiceBased =>
      isAnswerable &&
      (questionType == QuestionType.multipleChoice ||
          questionType == QuestionType.trueFalse ||
          choices.isNotEmpty);

  bool get needsAnswerReveal => isAnswerable && choices.isEmpty;

  /// A choice question with several correct keys: the learner selects every
  /// correct choice, then confirms.
  bool get isMultiSelect => isChoiceBased && answer.length > 1;

  /// Human-readable answer, e.g. `A` or `live, data`.
  String get answerLabel => answer.join(', ');

  String get displayFront =>
      (front != null && front!.trim().isNotEmpty) ? front! : content;

  String get displayBack {
    if (back != null && back!.trim().isNotEmpty) {
      return back!;
    }
    final joined = answer.join('\n\n');
    if (explanation.trim().isEmpty) {
      return joined;
    }
    return joined.isEmpty ? explanation : '$joined\n\n$explanation';
  }

  /// True when [key] is one of the correct answers (case-insensitive).
  ///
  /// Use it to highlight individual choices only; grade a submission with
  /// [isCorrectResponse].
  bool isCorrectChoiceKey(String key) {
    final normalized = _normalize(key);
    return answer.any((a) => _normalize(a) == normalized);
  }

  /// The single grading entry point for every answerable type.
  ///
  /// Choice questions compare the selected keys as a set, so a multi-select
  /// response is correct only when it contains every correct key and nothing
  /// else. All other types compare [responses] to [answer] element by element,
  /// in order. Comparison is case-insensitive and ignores surrounding
  /// whitespace.
  bool isCorrectResponse(List<String> responses) {
    if (answer.isEmpty || responses.length != answer.length) return false;
    if (isChoiceBased) {
      final expected = answer.map(_normalize).toSet();
      final actual = responses.map(_normalize).toSet();
      return actual.length == responses.length &&
          actual.length == expected.length &&
          actual.containsAll(expected);
    }
    for (var i = 0; i < answer.length; i++) {
      if (_normalize(responses[i]) != _normalize(answer[i])) return false;
    }
    return true;
  }

  static String _normalize(String value) => value.trim().toLowerCase();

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
      'sortOrder': sortOrder,
      'content': content,
      'choices': jsonEncode(choices.map((c) => c.toMap()).toList()),
      'answer': jsonEncode(answer),
      'explanation': explanation,
      'questionType': questionType.protocolValue,
      'front': front,
      'back': back,
      'format': format,
    };
  }

  factory Question.fromMap(Map<String, dynamic> map, {String? parentContent}) {
    return Question(
      id: map['id'] as int? ?? 0,
      bookId: map['bookId'] as int? ?? 0,
      nodeId: map['nodeId'] as String? ?? '',
      parentId: map['parentId'] as int?,
      sortOrder: map['sortOrder'] as int? ?? 0,
      content: map['content'] as String? ?? '',
      choices: _decodeChoices(map['choices']),
      answer: _decodeStringList(map['answer']),
      explanation: map['explanation'] as String? ?? '',
      questionType: QuestionType.fromProtocol(map['questionType'] as String?),
      front: map['front'] as String?,
      back: map['back'] as String?,
      parentContent: parentContent,
      format: map['format'] as String? ?? 'markdown',
    );
  }

  Question copyWith({
    int? id,
    int? bookId,
    String? nodeId,
    int? parentId,
    int? sortOrder,
    String? content,
    List<QuestionChoice>? choices,
    List<String>? answer,
    String? explanation,
    QuestionType? questionType,
    String? front,
    String? back,
    String? parentContent,
    String? format,
  }) {
    return Question(
      id: id ?? this.id,
      bookId: bookId ?? this.bookId,
      nodeId: nodeId ?? this.nodeId,
      parentId: parentId ?? this.parentId,
      sortOrder: sortOrder ?? this.sortOrder,
      content: content ?? this.content,
      choices: choices ?? this.choices,
      answer: answer ?? this.answer,
      explanation: explanation ?? this.explanation,
      questionType: questionType ?? this.questionType,
      front: front ?? this.front,
      back: back ?? this.back,
      parentContent: parentContent ?? this.parentContent,
      format: format ?? this.format,
    );
  }

  static List<QuestionChoice> _decodeChoices(dynamic raw) {
    final List<dynamic> list;
    if (raw is String && raw.trim().isNotEmpty) {
      final decoded = _tryDecode(raw);
      if (decoded is! List) return const [];
      list = decoded;
    } else if (raw is List) {
      list = raw;
    } else {
      return const [];
    }
    return list
        .whereType<Map>()
        .map((item) => QuestionChoice.fromMap(Map<String, dynamic>.from(item)))
        .toList();
  }

  static List<String> _decodeStringList(dynamic raw) {
    final List<dynamic> list;
    if (raw is String) {
      if (raw.trim().isEmpty) return const [];
      final decoded = _tryDecode(raw);
      if (decoded is List) {
        list = decoded;
      } else {
        return [raw];
      }
    } else if (raw is List) {
      list = raw;
    } else if (raw == null) {
      return const [];
    } else {
      return [raw.toString()];
    }
    return list
        .map((e) => e is String ? e : e.toString())
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }

  static dynamic _tryDecode(String source) {
    try {
      return jsonDecode(source);
    } catch (_) {
      return null;
    }
  }
}
