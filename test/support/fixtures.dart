import 'package:ezp/ezp.dart';
import 'package:gotit/data/models/question.dart';

/// A single-answer multiple-choice question with deliberately long text, so
/// layout tests exercise wrapping.
const Question longChoiceQuestion = Question(
  id: 1,
  bookId: 1,
  nodeId: 'n1',
  content:
      'Which of the following statements about photosynthesis in C4 plants '
      'is accurate when atmospheric carbon dioxide is low?',
  choices: [
    QuestionChoice(
      key: 'A',
      content:
          'Carbon is first fixed into a four-carbon compound in mesophyll '
          'cells before entering the Calvin cycle.',
    ),
    QuestionChoice(
      key: 'B',
      content: 'Rubisco operates directly in every mesophyll cell.',
    ),
    QuestionChoice(key: 'C', content: 'Light reactions stop entirely.'),
  ],
  answer: ['A'],
  explanation: 'PEP carboxylase concentrates CO2 for Rubisco.',
);

/// A multi-select variant of [longChoiceQuestion].
const Question multiSelectQuestion = Question(
  id: 2,
  bookId: 1,
  nodeId: 'n1',
  content: 'Select every prime number.',
  choices: [
    QuestionChoice(key: 'A', content: 'Two'),
    QuestionChoice(key: 'B', content: 'Four'),
    QuestionChoice(key: 'C', content: 'Five'),
  ],
  answer: ['A', 'C'],
);

/// A cloze question with two blanks.
const Question clozeQuestion = Question(
  id: 3,
  bookId: 1,
  nodeId: 'n1',
  content: 'The {{mitochondria}} is the powerhouse of the {{cell}}.',
  answer: ['mitochondria', 'cell'],
  questionType: QuestionType.cloze,
);

/// A flashcard with a long back side.
const Question flashcardQuestion = Question(
  id: 4,
  bookId: 1,
  nodeId: 'n1',
  questionType: QuestionType.flashcard,
  front: 'Define osmosis.',
  back:
      'The net movement of water molecules across a selectively permeable '
      'membrane from a region of lower solute concentration to higher.',
);
