import '../../data/models/question_choice.dart';
import '../../data/models/question_type.dart';

/// A fully validated, in-memory representation of an `.ezp` package, ready to
/// be persisted. Nothing is written to the database until this exists, so a
/// malformed package can never leave partial rows behind.
class ParsedPackage {
  final String name;
  final String? description;
  final List<ParsedNode> nodes;

  const ParsedPackage({
    required this.name,
    this.description,
    required this.nodes,
  });

  /// Answerable questions (passage containers are excluded).
  int get totalQuestions {
    // `answerableQuestionCount` already recurses, so only top-level nodes are
    // summed to avoid double counting.
    var total = 0;
    for (final node in nodes) {
      total += node.answerableQuestionCount;
    }
    return total;
  }

  int get totalNodes {
    var total = 0;
    void walk(List<ParsedNode> list) {
      for (final node in list) {
        total++;
        walk(node.children);
      }
    }

    walk(nodes);
    return total;
  }
}

class ParsedNode {
  final String? title;
  final List<ParsedQuestion> questions;
  final List<ParsedNode> children;

  const ParsedNode({
    this.title,
    this.questions = const [],
    this.children = const [],
  });

  /// Answerable questions in this node's entire subtree.
  int get answerableQuestionCount {
    var total = 0;
    for (final q in questions) {
      // `totalQuestionCount` excludes the passage container itself but counts
      // its nested answerable children.
      total += q.totalQuestionCount;
    }
    for (final child in children) {
      total += child.answerableQuestionCount;
    }
    return total;
  }
}

class ParsedQuestion {
  final QuestionType type;
  final String content;
  final List<QuestionChoice> choices;

  /// Canonical answers. Length > 1 only for multi-select / cloze.
  final List<String> answer;
  final String explanation;
  final String? front;
  final String? back;
  final String format;

  /// Passage children (empty for every other type).
  final List<ParsedQuestion> children;

  const ParsedQuestion({
    required this.type,
    this.content = '',
    this.choices = const [],
    this.answer = const [],
    this.explanation = '',
    this.front,
    this.back,
    this.format = 'markdown',
    this.children = const [],
  });

  bool get isAnswerable => type != QuestionType.passage;

  int get totalQuestionCount {
    var total = isAnswerable ? 1 : 0;
    for (final child in children) {
      total += child.totalQuestionCount;
    }
    return total;
  }
}
