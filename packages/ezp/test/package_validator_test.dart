import 'package:ezp/ezp.dart';
import 'package:test/test.dart';

Map<String, dynamic> _package({
  List<dynamic>? nodes,
  int version = 2,
  String name = 'Bank',
}) => {
  'format': 'ezp',
  'version': version,
  'name': name,
  'nodes':
      nodes ??
      [
        {
          'title': 'Chapter',
          'questions': [
            {
              'type': 'multiple_choice',
              'content': 'Q',
              'choices': [
                {'key': 'A', 'content': 'a'},
                {'key': 'B', 'content': 'b'},
              ],
              'answer': 'A',
            },
          ],
        },
      ],
};

void main() {
  group('PackageValidator', () {
    test('accepts a well-formed package', () {
      final parsed = PackageValidator.parse(_package());
      expect(parsed.name, 'Bank');
      expect(parsed.totalQuestions, 1);
      expect(parsed.totalNodes, 1);
    });

    test('rejects a non-matching version', () {
      expect(
        () => PackageValidator.parse(_package(version: 1)),
        throwsA(isA<PackageFormatException>()),
      );
    });

    test('rejects unknown fields with a path', () {
      try {
        PackageValidator.parse(_package()..['icon'] = 'x');
        fail('expected failure');
      } on PackageFormatException catch (e) {
        expect(e.issues.single.path, 'icon');
      }
    });

    test('rejects choice types without choices', () {
      expect(
        () => PackageValidator.parse(
          _package(
            nodes: [
              {
                'title': 'C',
                'questions': [
                  {'type': 'multiple_choice', 'content': 'Q', 'answer': 'A'},
                ],
              },
            ],
          ),
        ),
        throwsA(isA<PackageFormatException>()),
      );
    });

    test('rejects an answer key that matches no choice', () {
      expect(
        () => PackageValidator.parse(
          _package(
            nodes: [
              {
                'title': 'C',
                'questions': [
                  {
                    'type': 'multiple_choice',
                    'content': 'Q',
                    'choices': [
                      {'key': 'A', 'content': 'a'},
                    ],
                    'answer': 'Z',
                  },
                ],
              },
            ],
          ),
        ),
        throwsA(isA<PackageFormatException>()),
      );
    });

    List<ImportIssue> issuesFor(Map<String, dynamic> question) {
      try {
        PackageValidator.parse(
          _package(
            nodes: [
              {
                'title': 'C',
                'questions': [question],
              },
            ],
          ),
        );
        return const [];
      } on PackageFormatException catch (e) {
        return e.issues;
      }
    }

    const twoChoices = [
      {'key': 'A', 'content': 'a'},
      {'key': 'B', 'content': 'b'},
    ];

    test('accepts a multi-select answer list', () {
      expect(
        issuesFor({
          'type': 'multiple_choice',
          'content': 'Q',
          'choices': twoChoices,
          'answer': ['A', 'B'],
        }),
        isEmpty,
      );
    });

    test('rejects an answer key listed twice', () {
      final issues = issuesFor({
        'type': 'multiple_choice',
        'content': 'Q',
        'choices': twoChoices,
        'answer': ['A', 'a'],
      });
      expect(issues.single.message, contains('listed twice'));
    });

    test('rejects true_false with more than one answer', () {
      final issues = issuesFor({
        'type': 'true_false',
        'content': 'Q',
        'choices': twoChoices,
        'answer': ['A', 'B'],
      });
      expect(issues.single.message, contains('exactly one answer'));
    });

    test('rejects a cloze question that also carries an answer field', () {
      expect(
        () => PackageValidator.parse(
          _package(
            nodes: [
              {
                'title': 'C',
                'questions': [
                  {'type': 'cloze', 'content': 'a {{b}} c', 'answer': 'b'},
                ],
              },
            ],
          ),
        ),
        throwsA(isA<PackageFormatException>()),
      );
    });

    test('rejects a cloze question without markers', () {
      expect(
        () => PackageValidator.parse(
          _package(
            nodes: [
              {
                'title': 'C',
                'questions': [
                  {'type': 'cloze', 'content': 'no blanks here'},
                ],
              },
            ],
          ),
        ),
        throwsA(isA<PackageFormatException>()),
      );
    });

    test('rejects a passage without nested questions', () {
      expect(
        () => PackageValidator.parse(
          _package(
            nodes: [
              {
                'title': 'C',
                'questions': [
                  {'type': 'passage', 'content': 'A long passage.'},
                ],
              },
            ],
          ),
        ),
        throwsA(isA<PackageFormatException>()),
      );
    });

    test('rejects a package with no questions', () {
      expect(
        () => PackageValidator.parse(
          _package(
            nodes: [
              {'title': 'Empty'},
            ],
          ),
        ),
        throwsA(isA<PackageFormatException>()),
      );
    });

    test('rejects nesting beyond the depth limit', () {
      Map<String, dynamic> node = {
        'title': 'leaf',
        'questions': [
          {'type': 'fill_blank', 'content': 'x ___', 'answer': 'y'},
        ],
      };
      for (var i = 0; i < PackageValidator.maxNodeDepth + 2; i++) {
        node = {
          'title': 'n$i',
          'children': [node],
        };
      }
      expect(
        () => PackageValidator.parse(_package(nodes: [node])),
        throwsA(isA<PackageFormatException>()),
      );
    });

    test('cloze template parsing round-trips segments and answers', () {
      final template = ClozeTemplate.parse('The {{cat}} sat on the {{mat}}.');
      expect(template.answers, ['cat', 'mat']);
      expect(template.blankCount, 2);
      expect(template.stemMarkdown, 'The ______ sat on the ______.');
    });
  });
}
