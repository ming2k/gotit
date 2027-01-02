import 'dart:math' as math;

import 'node.dart';
import 'question.dart';

/// Inclusive, zero-based positions in the answerable whole-bank paper.
typedef ChapterRange = ({Node node, int firstIndex, int lastIndex});

List<ChapterRange> chapterRangesFor(List<Node> roots, List<Question> paper) {
  final first = <String, int>{};
  final last = <String, int>{};
  for (final (index, question) in paper.indexed) {
    first[question.nodeId] ??= index;
    last[question.nodeId] = index;
  }

  // Keep the table of contents in document order, but fold child positions
  // into each parent before deciding whether that chapter has a destination.
  final chapters = <Node>[];
  void visit(Node node, int depth) {
    chapters.add(node.copyWith(depth: depth));
    for (final child in node.children) {
      visit(child, depth + 1);
      final start = first[child.id];
      if (start == null) continue;
      first[node.id] = math.min(first[node.id] ?? start, start);
      last[node.id] = math.max(last[node.id] ?? -1, last[child.id]!);
    }
  }

  for (final root in roots) {
    visit(root, 0);
  }
  return [
    for (final node in chapters)
      if (first[node.id] case final start?)
        (node: node, firstIndex: start, lastIndex: last[node.id]!),
  ];
}
