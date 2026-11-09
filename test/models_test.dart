import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/data/models/book.dart';
import 'package:gotit/data/models/question.dart';
import 'package:gotit/data/models/question_choice.dart';
import 'package:gotit/data/models/question_type.dart';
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
        isMarked: true,
        answeredAt: 12345,
      );

      final map = answer.toMap();
      expect(map['isCorrect'], 1);
      expect(map['isMarked'], 1);

      final fromMap = UserAnswer.fromMap(map);
      expect(fromMap.responses, ['B']);
      expect(fromMap.isCorrect, true);
      expect(fromMap.isMarked, true);
      expect(fromMap.everWrong, false);
    });
  });
}
