import 'package:ezp/ezp.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/data/models/question.dart';
import 'package:gotit/data/models/question_search.dart';
import 'package:gotit/data/repositories/question_repository.dart';

import '../support/app_harness.dart';
import '../support/sqlite.dart';

void main() {
  setUpAll(useFfiSqlite);

  group('question search helpers', () {
    test('defaults enable stem and choices but leave explanation off', () {
      expect(QuestionSearchField.defaults, {
        QuestionSearchField.stem,
        QuestionSearchField.choices,
      });
    });

    test('toggleQuestionSearchField keeps at least one field active', () {
      var fields = QuestionSearchField.defaults;
      fields = toggleQuestionSearchField(fields, QuestionSearchField.choices);
      expect(fields, {QuestionSearchField.stem});

      // Attempting to turn off the last remaining field is a no-op.
      fields = toggleQuestionSearchField(fields, QuestionSearchField.stem);
      expect(fields, {QuestionSearchField.stem});

      fields = toggleQuestionSearchField(
        fields,
        QuestionSearchField.explanation,
      );
      expect(fields, {
        QuestionSearchField.stem,
        QuestionSearchField.explanation,
      });
    });

    test('tokenizeSearchQuery splits, deduplicates, and caps terms', () {
      expect(tokenizeSearchQuery('   '), isEmpty);
      expect(tokenizeSearchQuery('Carbon  carbon\tPROTON'), [
        'Carbon',
        'PROTON',
      ]);
      expect(
        tokenizeSearchQuery('t1 t2 t3 t4 t5 t6 t7 t8 t9 t10 t11 t12 t13 t14')
            .length,
        12,
      );
    });

    test(
      'matchQuestionFields avoids cloze spoilers and JSON false matches',
      () {
        const cloze = Question(
          id: 1,
          bookId: 1,
          questionType: QuestionType.cloze,
          content: 'The {{mitochondria}} powers the {{cell}}.',
          answer: ['mitochondria', 'cell'],
          explanation: 'Mitochondria synthesize ATP.',
        );
        expect(
          matchQuestionFields(
            cloze,
            ['mitochondria'],
            {QuestionSearchField.stem},
          ),
          isNull,
          reason:
              'Cloze hidden blank answers must not leak through stem search.',
        );
        expect(
          matchQuestionFields(cloze, ['powers'], {QuestionSearchField.stem}),
          {QuestionSearchField.stem},
        );
        expect(
          matchQuestionFields(
            cloze,
            ['mitochondria'],
            {QuestionSearchField.explanation},
          ),
          {QuestionSearchField.explanation},
        );

        const mc = Question(
          id: 2,
          bookId: 1,
          content: 'Which alkane has formula CH4?',
          choices: [
            QuestionChoice(key: 'A', content: 'Methane'),
            QuestionChoice(key: 'B', content: 'Ethane'),
          ],
          answer: ['A'],
        );
        expect(
          matchQuestionFields(mc, ['content'], {QuestionSearchField.choices}),
          isNull,
        );
        expect(
          matchQuestionFields(mc, ['key'], {QuestionSearchField.choices}),
          isNull,
        );
        expect(
          matchQuestionFields(
            mc,
            ['CH4', 'Methane'],
            {QuestionSearchField.stem, QuestionSearchField.choices},
          ),
          {QuestionSearchField.stem, QuestionSearchField.choices},
        );
      },
    );

    test(
      'extractMatchSnippet extracts choice, explanation, and passage text',
      () {
        const q = Question(
          id: 1,
          bookId: 1,
          parentContent:
              'Reading passage discussing quantum tunneling effects.',
          content: 'Which phenomenon is described above?',
          choices: [
            QuestionChoice(key: 'A', content: 'Thermionic emission'),
            QuestionChoice(key: 'B', content: 'Photoelectric effect'),
          ],
          explanation:
              'Because electrons cross a potential barrier, this is a classic '
              'example of wave-particle duality in modern physics.',
        );

        expect(
          extractMatchSnippet(q, ['phenomenon'], {QuestionSearchField.stem}),
          isNull,
        );
        expect(
          extractMatchSnippet(
            q,
            ['Photoelectric'],
            {QuestionSearchField.choices},
          ),
          'Photoelectric effect',
        );
        expect(
          extractMatchSnippet(
            q,
            ['duality'],
            {QuestionSearchField.explanation},
          ),
          contains('wave-particle duality'),
        );
        expect(
          extractMatchSnippet(q, ['tunneling'], {QuestionSearchField.stem}),
          contains('quantum tunneling'),
        );
      },
    );
  });

  group('QuestionRepository.searchInBook', () {
    final harness = AppHarness();

    setUp(() async {
      await harness.setUp();
      await harness.seedChemistryBook();
      await harness.db.insert('nodes', {
        'id': 'n2',
        'bookId': 1,
        'parentId': null,
        'title': 'Organic Chemistry',
        'questionCount': 3,
        'sortOrder': 1,
        'depth': 0,
      });
      // Passage container (id=10) + child (id=11)
      await harness.db.insert(
        'questions',
        const Question(
          id: 10,
          bookId: 1,
          nodeId: 'n2',
          sortOrder: 1,
          questionType: QuestionType.passage,
          content: 'Hydrocarbons consist solely of hydrogen and carbon.',
        ).toMap(),
      );
      await harness.db.insert(
        'questions',
        const Question(
          id: 11,
          bookId: 1,
          nodeId: 'n2',
          parentId: 10,
          sortOrder: 1,
          content: 'Which alkane has formula CH4?',
          choices: [
            QuestionChoice(key: 'A', content: 'Methane'),
            QuestionChoice(key: 'B', content: 'Ethane'),
          ],
          answer: ['A'],
          explanation: 'Methane is 100% saturated with single bonds.',
        ).toMap(),
      );
      // Flashcard with fallback answer-based back
      await harness.db.insert(
        'questions',
        const Question(
          id: 12,
          bookId: 1,
          nodeId: 'n2',
          sortOrder: 2,
          questionType: QuestionType.flashcard,
          content: 'Avogadro constant',
          front: 'What is Avogadro constant?',
          back: '6.022e23 mol^-1',
        ).toMap(),
      );
      await harness.db.insert(
        'questions',
        const Question(
          id: 13,
          bookId: 1,
          nodeId: 'n2',
          sortOrder: 3,
          questionType: QuestionType.flashcard,
          content: 'Boltzmann constant',
          answer: ['1.38e-23 J/K'],
        ).toMap(),
      );
    });

    tearDown(harness.tearDown);

    test(
      'default scope searches stems and choices, excluding explanations',
      () async {
        final repo = QuestionRepository(harness.appDb);

        // Present only in explanation of Q11.
        final defaultResult = await repo.searchInBook(1, '100%');
        expect(defaultResult.hits, isEmpty);

        // Present in choice of Q11.
        final choiceResult = await repo.searchInBook(1, 'Ethane');
        expect(choiceResult.hits.map((h) => h.question.id), [11]);
        expect(choiceResult.hits.single.matchedFields, {
          QuestionSearchField.choices,
        });

        // Present in parent passage of Q11 (passage container id=10 excluded).
        final passageResult = await repo.searchInBook(1, 'Hydrocarbons');
        expect(passageResult.hits.map((h) => h.question.id), [11]);
        expect(passageResult.hits.single.matchedFields, {
          QuestionSearchField.stem,
        });

        // Enabling explanation finds Q11 and literal % does not match all rows.
        final withExplanation = await repo.searchInBook(
          1,
          '100%',
          fields: {
            QuestionSearchField.stem,
            QuestionSearchField.choices,
            QuestionSearchField.explanation,
          },
        );
        expect(withExplanation.hits.map((h) => h.question.id), [11]);
        expect(withExplanation.hits.single.matchedFields, {
          QuestionSearchField.explanation,
        });
      },
    );

    test(
      'flashcard front and back follow stem and explanation scopes',
      () async {
        final repo = QuestionRepository(harness.appDb);

        final front = await repo.searchInBook(
          1,
          'Avogadro',
          fields: {QuestionSearchField.stem},
        );
        expect(front.hits.map((h) => h.question.id), [12]);

        final backExcluded = await repo.searchInBook(1, '6.022e23');
        expect(backExcluded.hits, isEmpty);

        final backIncluded = await repo.searchInBook(
          1,
          '6.022e23',
          fields: {QuestionSearchField.explanation},
        );
        expect(backIncluded.hits.map((h) => h.question.id), [12]);

        final fallbackBack = await repo.searchInBook(
          1,
          '1.38e-23',
          fields: {QuestionSearchField.explanation},
        );
        expect(fallbackBack.hits.map((h) => h.question.id), [13]);
      },
    );

    test(
      'choice search ignores JSON keys and pages past false positives',
      () async {
        final repo = QuestionRepository(harness.appDb);
        // Seed 15 choice questions whose JSON contains "content" and "key",
        // followed by one question whose choice text genuinely contains "content".
        for (var i = 0; i < 15; i++) {
          await harness.db.insert(
            'questions',
            Question(
              id: 100 + i,
              bookId: 1,
              nodeId: 'n2',
              sortOrder: 100 + i,
              content: 'Distractor $i',
              choices: const [
                QuestionChoice(key: 'A', content: 'Alpha'),
                QuestionChoice(key: 'B', content: 'Beta'),
              ],
              answer: const ['A'],
            ).toMap(),
          );
        }
        await harness.db.insert(
          'questions',
          const Question(
            id: 200,
            bookId: 1,
            nodeId: 'n2',
            sortOrder: 200,
            content: 'Which HTTP header specifies media type?',
            choices: [
              QuestionChoice(key: 'A', content: 'Content-Type'),
              QuestionChoice(key: 'B', content: 'Accept'),
            ],
            answer: ['A'],
          ).toMap(),
        );

        final result = await repo.searchInBook(
          1,
          'content',
          fields: {QuestionSearchField.choices},
          limit: 5,
        );
        expect(result.hits.map((h) => h.question.id), [200]);
        expect(result.hasMore, isFalse);
      },
    );

    test('reports hasMore accurately when results exceed limit', () async {
      final repo = QuestionRepository(harness.appDb);
      for (var i = 0; i < 6; i++) {
        await harness.db.insert(
          'questions',
          Question(
            id: 300 + i,
            bookId: 1,
            nodeId: 'n2',
            sortOrder: 300 + i,
            content: 'Isotope question $i',
            choices: const [QuestionChoice(key: 'A', content: 'Yes')],
            answer: const ['A'],
          ).toMap(),
        );
      }

      final exact = await repo.searchInBook(1, 'Isotope', limit: 6);
      expect(exact.hits, hasLength(6));
      expect(exact.hasMore, isFalse);

      final truncated = await repo.searchInBook(1, 'Isotope', limit: 4);
      expect(truncated.hits, hasLength(4));
      expect(truncated.hasMore, isTrue);
    });
  });
}
