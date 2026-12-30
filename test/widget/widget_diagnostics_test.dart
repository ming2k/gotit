import 'dart:io';

import 'package:ezp/ezp.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/data/models/node.dart';
import 'package:gotit/data/models/practice_scope.dart';
import 'package:gotit/data/models/question.dart';
import 'package:gotit/ui/common/confirmation_dialog.dart';
import 'package:gotit/ui/common/dopamine_progress_bar.dart';
import 'package:gotit/ui/common/empty_state.dart';
import 'package:gotit/ui/common/error_state.dart';
import 'package:gotit/ui/common/image_lightbox.dart';
import 'package:gotit/ui/common/markdown_view.dart';
import 'package:gotit/ui/common/metric_card.dart';
import 'package:gotit/ui/common/app_card.dart';
import 'package:gotit/ui/screens/practice/components/choice_question_view.dart';
import 'package:gotit/ui/screens/practice/components/cloze_input_view.dart';
import 'package:gotit/ui/screens/practice/components/flashcard_view.dart';
import 'package:gotit/ui/screens/practice/components/node_picker_sheet.dart';
import 'package:gotit/ui/screens/practice/components/overview_sheet.dart';
import 'package:gotit/ui/screens/practice/components/quiz_choice_card.dart';
import 'package:gotit/ui/screens/practice/practice_screen.dart';
import 'package:gotit/ui/screens/settings/components/provider_logo.dart';
import 'package:gotit/ui/screens/settings/components/settings_widgets.dart';
import 'package:gotit/ui/screens/test/test_result_view.dart';
import 'package:gotit/ui/screens/test/test_screen.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fixtures.dart';

/// Rendered `name: value` pairs of [widget]'s diagnostics, exactly as the
/// Widget Inspector and `debugDumpApp` show them (hidden defaults excluded).
Map<String, String> _describe(Diagnosticable widget) {
  return {
    for (final property in widget.toDiagnosticsNode().getProperties())
      if (!property.isFiltered(DiagnosticLevel.info) && property.name != null)
        property.name!: _unquote(property.toDescription()),
  };
}

/// `StringProperty` renders values in double quotes; compare bare text.
String _unquote(String value) =>
    value.length >= 2 && value.startsWith('"') && value.endsWith('"')
    ? value.substring(1, value.length - 1)
    : value;

/// Public widgets that take no configuration, so they have nothing to report.
const Set<String> _widgetsWithoutConfiguration = {
  'AiTutorSettingsScreen',
  'AppearanceSettingsScreen',
  'PracticeSettingsScreen',
};

void main() {
  group('diagnostics describe component state', () {
    test('QuizChoiceCard reports key, selection, and answer state', () {
      final props = _describe(
        QuizChoiceCard(
          choice: const QuestionChoice(key: 'B', content: 'Secret text'),
          multiSelect: true,
          isSelected: true,
          showAnswer: true,
          isCorrectChoice: false,
          onTap: () {},
        ),
      );
      expect(props['choiceKey'], 'B');
      expect(props['multiSelect'], 'multi-select');
      expect(props['isSelected'], 'selected');
      expect(props['showAnswer'], 'answer shown');
      expect(props.containsKey('isCorrectChoice'), isFalse);
      expect(props['onTap'], 'has onTap');
    });

    test('ChoiceQuestionView reports identity, type, and response count', () {
      final props = _describe(
        const ChoiceQuestionView(
          question: multiSelectQuestion,
          responses: ['A'],
          showAnswer: false,
        ),
      );
      expect(props['questionId'], '2');
      expect(props['questionType'], 'multipleChoice');
      expect(props['multiSelect'], 'multi-select');
      expect(props['responseCount'], '1');
      expect(props.containsKey('responses'), isFalse);
      expect(props['onSubmit'], isNull, reason: 'null callbacks are hidden');
    });

    test('ClozeInputView and FlashcardView report progress flags', () {
      expect(
        _describe(
          const ClozeInputView(
            question: clozeQuestion,
            responses: ['typed answer'],
            showAnswer: true,
          ),
        ),
        allOf(
          containsPair('questionId', '3'),
          containsPair('responseCount', '1'),
          containsPair('showAnswer', 'answer shown'),
        ),
      );
      expect(
        _describe(
          const FlashcardView(question: flashcardQuestion, revealed: true),
        ),
        allOf(
          containsPair('questionId', '4'),
          containsPair('revealed', 'revealed'),
        ),
      );
    });

    test('sheets report sizes and position', () {
      expect(
        _describe(
          NodePickerSheet(
            nodes: const [Node(id: 'n1', bookId: 1, title: 'One')],
            currentPartitionId: 'n1',
            onNodeSelected: (_) {},
          ),
        ),
        allOf(
          containsPair('nodeCount', '1'),
          containsPair('currentPartitionId', 'n1'),
        ),
      );
      expect(
        _describe(
          OverviewSheet(
            items: List.filled(12, (
              status: QuestionStatus.unanswered,
              starred: false,
            )),
            currentIndex: 3,
            onSelectQuestion: (_) {},
          ),
        ),
        allOf(
          containsPair('totalQuestions', '12'),
          containsPair('currentIndex', '3'),
        ),
      );
    });

    test('screens report their routing arguments', () {
      expect(
        _describe(
          const PracticeScreen(
            bookId: 7,
            scope: ChapterScope('ch-2'),
            mode: 'practice',
          ),
        ),
        allOf(
          containsPair('bookId', '7'),
          containsPair('scope', 'ChapterScope(ch-2)'),
          containsPair('mode', 'practice'),
        ),
      );
      expect(
        _describe(const TestScreen(bookId: 7, questionCount: 20)),
        allOf(
          containsPair('bookId', '7'),
          containsPair('questionCount', '20'),
          isNot(contains('nodeId')),
        ),
      );
      expect(
        _describe(const TestResultScreen(sessionId: 42)),
        containsPair('sessionId', '42'),
      );
      expect(
        _describe(
          TestResultView(
            questions: const [longChoiceQuestion],
            answers: const {},
            elapsedSeconds: 95,
            starredIds: const {1},
            onToggleStar: (_) {},
            onAskAi: (_) {},
            onPracticeMistakes: () {},
            onDone: () {},
          ),
        ),
        allOf(
          containsPair('questionCount', '1'),
          containsPair('answeredCount', '0'),
          containsPair('starredCount', '1'),
          containsPair('elapsedSeconds', '95s'),
          containsPair('onToggleStar', 'has onToggleStar'),
          containsPair('onAskAi', 'has onAskAi'),
        ),
      );
    });

    test('PracticeScope values describe themselves', () {
      expect(const BookScope().toString(), 'BookScope()');
      expect(
        const ReviewScope(ReviewSet.starred).toString(),
        'ReviewScope(starred)',
      );
      expect(
        const QuestionIdsScope([1, 2, 3]).toString(),
        'QuestionIdsScope(3 questions)',
      );
    });

    test('common widgets report their configuration', () {
      expect(
        _describe(const DopamineProgressBar(progress: 0.25)),
        containsPair('progress', '25.0%'),
      );
      expect(
        _describe(
          const ConfirmationDialog(
            title: 'Delete?',
            message: 'Gone forever',
            isDestructive: true,
          ),
        ),
        allOf(
          containsPair('title', 'Delete?'),
          containsPair('isDestructive', 'destructive'),
        ),
      );
      expect(
        _describe(const EmptyState(icon: Icons.inbox, title: 'Nothing')),
        containsPair('title', 'Nothing'),
      );
      expect(
        _describe(ErrorState(onRetry: () {})),
        containsPair('onRetry', 'has onRetry'),
      );
      expect(
        _describe(const MetricCard(label: 'Accuracy', value: '80%')),
        allOf(containsPair('label', 'Accuracy'), containsPair('value', '80%')),
      );
      expect(
        _describe(AppCard(onTap: () {}, child: const SizedBox())),
        containsPair('onTap', 'has onTap'),
      );
      expect(
        _describe(const ProviderLogo(providerId: 'openai')),
        containsPair('providerId', 'openai'),
      );
      expect(
        _describe(
          SettingsSwitchTile(title: 'Sound', value: true, onChanged: (_) {}),
        ),
        allOf(
          containsPair('title', 'Sound'),
          containsPair('value', 'on'),
          containsPair('onChanged', 'has onChanged'),
        ),
      );
      expect(
        _describe(const SettingsTile(title: 'Version', enabled: false)),
        containsPair('enabled', 'disabled'),
      );
    });
  });

  group('diagnostics never expose learner content', () {
    test('MarkdownView reports size and features, not the text', () {
      const secret = r'Private note with math $x^2$';
      final props = _describe(
        const MarkdownView(data: secret, dense: true, zoomImages: false),
      );
      expect(props['dataLength'], '${secret.length} chars');
      expect(props['hasMath'], 'math');
      expect(props['dense'], 'dense');
      expect(props['zoomImages'], 'no image zoom');
      expect(props.values.join(' '), isNot(contains('Private note')));

      final lightboxProps = _describe(
        const ImageLightbox(image: SizedBox(), caption: 'Private diagram note'),
      );
      expect(lightboxProps['hasCaption'], 'caption');
      expect(
        lightboxProps.values.join(' '),
        isNot(contains('Private diagram')),
      );
    });

    test('question widgets never include stems, choices, or typed answers', () {
      final rendered = [
        _describe(
          const ChoiceQuestionView(
            question: longChoiceQuestion,
            responses: [],
            showAnswer: true,
          ),
        ),
        _describe(
          const ClozeInputView(
            question: clozeQuestion,
            responses: ['my typed secret'],
            showAnswer: false,
          ),
        ),
        _describe(
          const FlashcardView(question: flashcardQuestion, revealed: true),
        ),
        _describe(
          const QuizChoiceCard(
            choice: QuestionChoice(key: 'A', content: 'Choice body'),
            multiSelect: false,
            isSelected: false,
            showAnswer: false,
            isCorrectChoice: true,
          ),
        ),
      ].expand((props) => props.values).join(' ');

      for (final leak in [
        'photosynthesis',
        'mitochondria',
        'my typed secret',
        'osmosis',
        'Choice body',
      ]) {
        expect(rendered, isNot(contains(leak)), reason: leak);
      }
    });
  });

  test('every configurable public widget overrides debugFillProperties', () {
    final declaration = RegExp(
      r'^class ([A-Z]\w*) extends (?:StatelessWidget|StatefulWidget) \{',
      multiLine: true,
    );
    final missing = <String>[];
    for (final entity in Directory('lib/ui').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final source = entity.readAsStringSync();
      final matches = declaration.allMatches(source).toList();
      for (var i = 0; i < matches.length; i++) {
        final name = matches[i].group(1)!;
        final end = i + 1 < matches.length
            ? matches[i + 1].start
            : source.length;
        final body = source.substring(matches[i].end, end);
        if (!body.contains('void debugFillProperties(') &&
            !_widgetsWithoutConfiguration.contains(name)) {
          missing.add('$name (${entity.path})');
        }
      }
    }
    expect(
      missing,
      isEmpty,
      reason:
          'Add debugFillProperties (see docs/dev/guides/widget-inspector.md) or, if '
          'the widget takes no configuration, list it in '
          '_widgetsWithoutConfiguration.',
    );
  });
}
