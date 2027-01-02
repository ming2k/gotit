import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/data/models/chapter_range.dart';
import 'package:gotit/data/models/node.dart';
import 'package:gotit/data/models/question.dart';

void main() {
  test(
    'chapter destinations follow paper positions and skip empty branches',
    () {
      const nodes = [
        Node(id: 'empty', bookId: 1, questionCount: 10),
        Node(
          id: 'parent',
          bookId: 1,
          children: [
            Node(
              id: 'section',
              bookId: 1,
              children: [Node(id: 'leaf', bookId: 1)],
            ),
            Node(id: 'empty-child', bookId: 1),
          ],
        ),
        Node(id: 'last', bookId: 1),
      ];
      const paper = [
        Question(id: 70, bookId: 1),
        Question(id: 42, bookId: 1, nodeId: 'parent'),
        Question(id: 8, bookId: 1, nodeId: 'leaf'),
        Question(id: 1, bookId: 1, nodeId: 'last'),
      ];

      final chapters = chapterRangesFor(nodes, paper);
      expect(
        [
          for (final c in chapters)
            (c.node.id, c.node.depth, c.firstIndex, c.lastIndex),
        ],
        [
          ('parent', 0, 1, 2),
          ('section', 1, 2, 2),
          ('leaf', 2, 2, 2),
          ('last', 0, 3, 3),
        ],
      );
      expect(chapterRangesFor(nodes, const []), isEmpty);
    },
  );
}
