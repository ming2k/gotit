import '../spec.dart';
import '../validation/package_validator.dart';
import 'question_choice.dart';
import 'question_type.dart';

/// A fully validated, in-memory representation of an `.ezp` package.
///
/// Only [PackageValidator] produces instances, so holding one proves the
/// manifest is well formed: consumers never see a partially parsed package.
final class ParsedPackage {
  /// Display name of the question bank.
  final String name;

  /// Optional author-supplied summary.
  final String? description;

  /// Top-level nodes (chapters) in document order.
  final List<ParsedNode> nodes;

  /// Creates a parsed package.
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

  /// Number of nodes at every depth.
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

/// A chapter or section of a [ParsedPackage].
final class ParsedNode {
  /// Optional heading.
  final String? title;

  /// Questions directly under this node.
  final List<ParsedQuestion> questions;

  /// Nested sub-nodes.
  final List<ParsedNode> children;

  /// Creates a node.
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

/// A validated question. Per-type invariants already hold.
final class ParsedQuestion {
  /// The question kind.
  final QuestionType type;

  /// Stem in [format]; empty for flashcards.
  final String content;

  /// Options of a choice-based question; empty otherwise.
  final List<QuestionChoice> choices;

  /// Canonical answers. Length > 1 only for multi-select / cloze.
  final List<String> answer;

  /// Optional worked explanation shown after answering.
  final String explanation;

  /// Flashcard prompt side.
  final String? front;

  /// Flashcard answer side.
  final String? back;

  /// Content format of [content] and [explanation].
  final String format;

  /// Passage children (empty for every other type).
  final List<ParsedQuestion> children;

  /// Creates a question.
  const ParsedQuestion({
    required this.type,
    this.content = '',
    this.choices = const [],
    this.answer = const [],
    this.explanation = '',
    this.front,
    this.back,
    this.format = EzpSpec.defaultContentFormat,
    this.children = const [],
  });

  /// Whether the learner answers this item (passages are containers).
  bool get isAnswerable => type != QuestionType.passage;

  /// This question plus nested answerable children, excluding containers.
  int get totalQuestionCount {
    var total = isAnswerable ? 1 : 0;
    for (final child in children) {
      total += child.totalQuestionCount;
    }
    return total;
  }
}
