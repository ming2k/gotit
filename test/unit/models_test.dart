import 'package:ezp/ezp.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/data/models/book.dart';
import 'package:gotit/data/models/question.dart';
import 'package:gotit/data/models/test_snapshot.dart';
import 'package:gotit/data/models/user_answer.dart';

void main() {
  group('Model Serialization Tests', () {
    test('QuestionChoice serialization and parsing', () {
      const choice = QuestionChoice(key: 'A', content: 'Option 1');
      final map = choice.toMap();
      expect(map['key'], 'A');
      expect(map['content'], 'Option 1');

      final fromMap = QuestionChoice.fromMap(map);
      expect(fromMap.key, 'A');
      expect(fromMap.content, 'Option 1');
    });

    test('Question serialization keeps answers as an ordered list', () {
      const question = Question(
        id: 10,
        bookId: 1,
        content: 'What is 2+2?',
        answer: ['B'],
        explanation: 'Because 2+2 = 4',
        choices: [
          QuestionChoice(key: 'A', content: '3'),
          QuestionChoice(key: 'B', content: '4'),
        ],
        questionType: QuestionType.multipleChoice,
      );

      final map = question.toMap();
      expect(map['id'], 10);
      expect(map['questionType'], 'multiple_choice');

      final fromMap = Question.fromMap(map);
      expect(fromMap.id, 10);
      expect(fromMap.answer, ['B']);
      expect(fromMap.choices.length, 2);
      expect(fromMap.getChoiceContent('B'), '4');
      expect(fromMap.isChoiceBased, true);
    });

    test('Question supports multi-value answers and flashcard front/back', () {
      const cloze = Question(
        bookId: 1,
        answer: ['live', 'data'],
        questionType: QuestionType.cloze,
      );
      expect(cloze.answerLabel, 'live, data');
      expect(cloze.isCorrectResponse(['live', 'data']), true);
      expect(cloze.isCorrectResponse(['live', 'wrong']), false);
      expect(cloze.isCorrectResponse(['live']), false);

      const card = Question(
        bookId: 1,
        questionType: QuestionType.flashcard,
        front: 'Front side',
        back: 'Back side',
      );
      expect(card.displayFront, 'Front side');
      expect(card.displayBack, 'Back side');
    });

    test('choice questions grade the whole selection as a set', () {
      const choices = [
        QuestionChoice(key: 'A', content: '2'),
        QuestionChoice(key: 'B', content: '4'),
        QuestionChoice(key: 'C', content: '7'),
      ];
      const multi = Question(
        bookId: 1,
        choices: choices,
        answer: ['A', 'C'],
        questionType: QuestionType.multipleChoice,
      );
      expect(multi.isMultiSelect, isTrue);
      expect(multi.isCorrectResponse(['A', 'C']), isTrue);
      expect(multi.isCorrectResponse(['C', 'a']), isTrue);
      expect(multi.isCorrectResponse(['A']), isFalse);
      expect(multi.isCorrectResponse(['A', 'B', 'C']), isFalse);
      expect(multi.isCorrectResponse(['A', 'B']), isFalse);
      expect(multi.isCorrectResponse(['A', 'A']), isFalse);
      expect(multi.isCorrectResponse(const []), isFalse);
      expect(multi.isCorrectChoiceKey('C'), isTrue);

      const single = Question(
        bookId: 1,
        choices: choices,
        answer: ['B'],
        questionType: QuestionType.multipleChoice,
      );
      expect(single.isMultiSelect, isFalse);
      expect(single.isCorrectResponse(['b']), isTrue);
      expect(single.isCorrectResponse(['A']), isFalse);
    });

    test('cloze responses stay order-sensitive', () {
      const cloze = Question(
        bookId: 1,
        answer: ['live', 'data'],
        questionType: QuestionType.cloze,
      );
      expect(cloze.isMultiSelect, isFalse);
      expect(cloze.isCorrectResponse(['data', 'live']), isFalse);
    });

    test('Book displayName falls back to sourceName', () {
      const bookWithName = Book(
        id: 1,
        contentHash: 'hash-a',
        sourceName: 'math.ezp',
        name: 'Calculus 101',
        createdAt: 0,
        updatedAt: 0,
      );
      expect(bookWithName.displayName, 'Calculus 101');
      expect(bookWithName.packageId, 'hash-a');

      const bookWithoutName = Book(
        id: 2,
        contentHash: 'hash-b',
        sourceName: 'physics.ezp',
        createdAt: 0,
        updatedAt: 0,
      );
      expect(bookWithoutName.displayName, 'physics.ezp');
    });

    test('UserAnswer maps responses and boolean flags', () {
      const answer = UserAnswer(
        questionId: 5,
        bookId: 1,
        responses: ['B'],
        isCorrect: true,
        answeredAt: 12345,
      );

      final map = answer.toMap();
      expect(map['isCorrect'], 1);
      expect(map.containsKey('isMarked'), isFalse);

      final fromMap = UserAnswer.fromMap(map);
      expect(fromMap.responses, ['B']);
      expect(fromMap.isCorrect, true);
    });
  });

  group('TestSnapshot', () {
    test('records every question in exam order, answered or not', () {
      const questions = [
        Question(id: 7, bookId: 1),
        Question(id: 3, bookId: 1),
        Question(id: 5, bookId: 1),
      ];
      final json = TestSnapshot.encode(questions, {
        5: const UserAnswer(
          questionId: 5,
          responses: ['B'],
          isCorrect: false,
          answeredAt: 0,
        ),
        7: const UserAnswer(
          questionId: 7,
          responses: ['A'],
          isCorrect: true,
          answeredAt: 0,
        ),
      });

      final entries = TestSnapshot.decode(json);
      expect(entries.map((e) => e.questionId), [7, 3, 5]);
      expect(entries.map((e) => e.isCorrect), [true, null, false]);
      expect(entries.map((e) => e.isAnswered), [true, false, true]);
      expect(entries.last.responses, ['B']);
    });

    test('decodes v1 snapshots and tolerates malformed values', () {
      expect(
        TestSnapshot.decode(
          '[{"questionId":1,"responses":["A"],"isCorrect":true}]',
        ).single.responses,
        ['A'],
      );
      final entries = TestSnapshot.decode(
        '[{"questionId":1,"isCorrect":"bad"},{"questionId":2}]',
      );
      expect(entries.single.questionId, 2);
      expect(entries.single.isAnswered, isFalse);
      expect(TestSnapshot.decode(null), isEmpty);
      expect(TestSnapshot.decode('not json'), isEmpty);
      expect(TestSnapshot.decode('{"questionId":1}'), isEmpty);
      expect(TestSnapshot.decode('[{"responses":[]}]'), isEmpty);
    });
  });
}
