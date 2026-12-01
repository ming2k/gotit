import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_keys.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/database/app_database.dart';
import '../../../data/models/practice_scope.dart';
import '../../../data/models/question.dart';
import '../../../data/models/question_type.dart';
import '../../../data/models/test_snapshot.dart';
import '../../../data/models/user_answer.dart';
import '../../../data/repositories/book_repository.dart';
import '../../../data/repositories/question_repository.dart';
import '../../../data/repositories/study_session_repository.dart';
import '../../../domain/import/cloze_template.dart';
import '../../../domain/services/package_service.dart';
import '../../../l10n/l10n.dart';
import '../../../platform/app_paths.dart';
import '../../../platform/file_dialog.dart';
import '../../common/error_state.dart';
import '../../common/markdown_view.dart';
import '../../common/metric_card.dart';
import '../practice/practice_screen.dart';

/// Score, counts, and per-question review of one simulated test.
///
/// Shared by a just-submitted test (`TestScreen`) and a past one
/// ([TestResultScreen]) so both read identically.
class TestResultView extends StatelessWidget {
  final List<Question> questions;
  final Map<int, UserAnswer> answers;
  final int elapsedSeconds;
  final String? imageBasePath;
  final VoidCallback onPracticeMistakes;
  final VoidCallback onDone;

  const TestResultView({
    super.key,
    required this.questions,
    required this.answers,
    required this.elapsedSeconds,
    required this.onPracticeMistakes,
    required this.onDone,
    this.imageBasePath,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final total = questions.length;
    final correctCount = answers.values
        .where((a) => a.isCorrect == true)
        .length;
    final wrongCount = answers.values.where((a) => a.isCorrect == false).length;
    final unanswered = total - correctCount - wrongCount;
    final accuracy = total > 0 ? (correctCount / total * 100).round() : 0;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            children: [
              Text(
                '$accuracy%',
                style: theme.textTheme.displayMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: accuracy >= 60
                      ? AppColors.successColor
                      : AppColors.errorColor,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                accuracy >= 80
                    ? context.l10n.excellentWork
                    : (accuracy >= 60
                          ? context.l10n.passed
                          : context.l10n.needsMorePractice),
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                context.l10n.timeSpent(
                  Formatters.formatSeconds(elapsedSeconds),
                ),
                style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: MetricCard(
                label: context.l10n.correct,
                value: '$correctCount',
                valueColor: AppColors.successColor,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: MetricCard(
                label: context.l10n.wrong,
                value: '$wrongCount',
                valueColor: AppColors.errorColor,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: MetricCard(
                label: context.l10n.unanswered,
                value: '$unanswered',
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        Text(
          context.l10n.questionReview,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 8),
        for (final (index, question) in questions.indexed)
          _ReviewTile(
            index: index,
            question: question,
            answer: answers[question.id],
            imageBasePath: imageBasePath,
          ),
        const SizedBox(height: 20),
        if (wrongCount > 0) ...[
          FilledButton.icon(
            key: AppKeys.testPracticeMistakesButton,
            onPressed: onPracticeMistakes,
            icon: const Icon(Icons.replay_rounded),
            label: Text(context.l10n.practiceTestMistakes),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            key: AppKeys.testFinishButton,
            onPressed: onDone,
            child: Text(context.l10n.done),
          ),
        ] else
          FilledButton(
            key: AppKeys.testFinishButton,
            onPressed: onDone,
            child: Text(context.l10n.done),
          ),
      ],
    );
  }
}

class _ReviewTile extends StatelessWidget {
  final int index;
  final Question question;
  final UserAnswer? answer;
  final String? imageBasePath;

  const _ReviewTile({
    required this.index,
    required this.question,
    required this.answer,
    required this.imageBasePath,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final stem = question.questionType == QuestionType.cloze
        ? ClozeTemplate.parse(question.content).stemMarkdown
        : question.content;
    final answer = this.answer;
    final isUnanswered = answer == null || answer.isCorrect == null;
    final isCorrect = answer?.isCorrect == true;

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ExpansionTile(
        leading: CircleAvatar(
          radius: 14,
          backgroundColor: isUnanswered
              ? theme.colorScheme.surfaceContainerHighest
              : (isCorrect ? AppColors.successColor : AppColors.errorColor),
          child: Text(
            '${index + 1}',
            style: TextStyle(
              fontSize: 12,
              color: isUnanswered ? theme.colorScheme.onSurface : Colors.white,
            ),
          ),
        ),
        title: Text(stem, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          isUnanswered
              ? context.l10n.notAnsweredAnswer(question.answerLabel)
              : context.l10n.yourAnswerCorrect(
                  answer.responseLabel,
                  question.answerLabel,
                ),
          style: TextStyle(
            color: isUnanswered
                ? theme.colorScheme.onSurfaceVariant
                : (isCorrect ? AppColors.successColor : AppColors.errorColor),
            fontSize: 12,
          ),
        ),
        children: [
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                MarkdownView(
                  data: question.content,
                  imageBasePath: imageBasePath,
                ),
                if (question.explanation.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  const Divider(),
                  const SizedBox(height: 6),
                  Text(
                    context.l10n.explanationColon,
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  MarkdownView(
                    data: question.explanation,
                    imageBasePath: imageBasePath,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A past test reopened from Book Detail's test history.
class TestResultScreen extends StatefulWidget {
  final int sessionId;

  const TestResultScreen({super.key, required this.sessionId});

  static Future<void> open(BuildContext context, {required int sessionId}) {
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TestResultScreen(sessionId: sessionId),
      ),
    );
  }

  @override
  State<TestResultScreen> createState() => _TestResultScreenState();
}

class _TestResultScreenState extends State<TestResultScreen> {
  late final AppDatabase _database;
  int _bookId = 0;
  List<Question> _questions = const [];
  Map<int, UserAnswer> _answers = const {};
  int _elapsedSeconds = 0;
  String? _imageBasePath;
  bool _isLoading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _database = context.read<AppDatabase>();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _failed = false;
    });
    try {
      final session = await StudySessionRepository(_database)
          .getSessionById(widget.sessionId);
      if (session == null) {
        if (mounted) Navigator.of(context).pop();
        return;
      }
      final entries = TestSnapshot.decode(session.answersJson);
      final byId = {
        for (final q in await QuestionRepository(
          _database,
        ).getQuestionsByIds([for (final e in entries) e.questionId]))
          q.id: q,
      };
      final book = await BookRepository(_database).getBookById(session.bookId);
      final imageBasePath = book == null || !mounted
          ? null
          : await PackageService(
              paths: context.read<AppPaths>(),
              database: _database,
              fileDialog: context.read<FileDialogPort>(),
            ).getPackageImagePath(book.contentHash);

      if (!mounted) return;
      setState(() {
        _bookId = session.bookId;
        // Exam order; questions removed with a deleted package are skipped.
        _questions = [for (final e in entries) ?byId[e.questionId]];
        _answers = {
          for (final e in entries)
            if (e.isAnswered)
              e.questionId: UserAnswer(
                questionId: e.questionId,
                bookId: session.bookId,
                responses: e.responses,
                isCorrect: e.isCorrect,
                answeredAt: session.lastActiveTime,
              ),
        };
        _elapsedSeconds = session.elapsedSeconds;
        _imageBasePath = imageBasePath;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _failed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.l10n.testResults)),
      body: _failed
          ? ErrorState(onRetry: _load)
          : _isLoading
          ? const Center(child: CircularProgressIndicator())
          : TestResultView(
              questions: _questions,
              answers: _answers,
              elapsedSeconds: _elapsedSeconds,
              imageBasePath: _imageBasePath,
              onPracticeMistakes: () {
                final wrongIds = [
                  for (final q in _questions)
                    if (_answers[q.id]?.isCorrect == false) q.id,
                ];
                if (wrongIds.isEmpty) return;
                PracticeScreen.open(
                  context,
                  bookId: _bookId,
                  scope: QuestionIdsScope(wrongIds),
                );
              },
              onDone: () => Navigator.of(context).pop(),
            ),
    );
  }
}
