import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_keys.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/database/app_database.dart';
import '../../../data/models/book.dart';
import '../../../data/models/question.dart';
import '../../../data/models/question_type.dart';
import '../../../data/models/study_session.dart';
import '../../../data/models/user_answer.dart';
import '../../../data/repositories/book_repository.dart';
import '../../../data/repositories/question_repository.dart';
import '../../../data/repositories/settings_repository.dart';
import '../../../data/repositories/study_result_repository.dart';
import '../../../data/repositories/study_session_repository.dart';
import '../../../data/repositories/user_answer_repository.dart';
import '../../../domain/import/cloze_template.dart';
import '../../../domain/services/package_service.dart';
import '../../../l10n/l10n.dart';
import '../../../platform/app_paths.dart';
import '../../../platform/file_dialog.dart';
import '../../common/confirmation_dialog.dart';
import '../../common/empty_state.dart';
import '../../common/error_state.dart';
import '../../common/markdown_view.dart';
import '../../common/metric_card.dart';
import '../practice/components/cloze_input_view.dart';
import '../practice/components/quiz_choice_card.dart';

class TestScreen extends StatefulWidget {
  final int bookId;
  final PackageService? packageService;

  const TestScreen({super.key, required this.bookId, this.packageService});

  @override
  State<TestScreen> createState() => _TestScreenState();
}

class _TestScreenState extends State<TestScreen> with WidgetsBindingObserver {
  late final BookRepository _bookRepo;
  late final QuestionRepository _questionRepo;
  late final StudySessionRepository _sessionRepo;
  late final StudyResultRepository _resultRepo;
  late final UserAnswerRepository _answerRepo;
  late final PackageService _packageService;

  Book? _book;
  List<Question> _questions = [];
  final Map<int, UserAnswer> _answers = {};
  int _currentIndex = 0;
  int _elapsedSeconds = 0;
  int _sessionId = -1;
  String? _imageBasePath;
  Timer? _timer;
  DateTime _startedAt = DateTime.now();
  bool _isLoading = true;
  String? _loadError;
  bool _isSubmitted = false;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    final database = context.read<AppDatabase>();
    final paths = context.read<AppPaths>();
    _bookRepo = BookRepository(database);
    _questionRepo = QuestionRepository(database);
    _sessionRepo = StudySessionRepository(database);
    _resultRepo = StudyResultRepository(database);
    _answerRepo = UserAnswerRepository(database);
    _packageService =
        widget.packageService ??
        PackageService(
          paths: paths,
          database: database,
          fileDialog: context.read<FileDialogPort>(),
        );
    WidgetsBinding.instance.addObserver(this);
    _loadTest();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _tick();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  void _tick() {
    if (!mounted || _isSubmitted || _isLoading) return;
    setState(() {
      _elapsedSeconds = DateTime.now().difference(_startedAt).inSeconds;
    });
  }

  Future<void> _loadTest() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final settings = context.read<SettingsRepository>();
      final book = await _bookRepo.getBookById(widget.bookId);
      if (book == null) {
        if (mounted) Navigator.of(context).pop();
        return;
      }

      _imageBasePath = await _packageService.getPackageImagePath(
        book.contentHash,
      );

      final answerable =
          (await _questionRepo.getAnswerableQuestions(widget.bookId))
              .where((q) => q.questionType != QuestionType.flashcard)
              .toList()
            ..shuffle();

      final count = settings.testQuestionCount.clamp(1, answerable.length);
      final selectedQuestions = answerable.take(count).toList();

      final now = DateTime.now().millisecondsSinceEpoch;
      final sessionId = await _sessionRepo.saveSession(
        StudySession(
          bookId: widget.bookId,
          mode: 'Test',
          startTime: now,
          lastActiveTime: now,
          currentIndex: 0,
          totalQuestions: selectedQuestions.length,
        ),
      );

      _startedAt = DateTime.now();
      _timer?.cancel();
      _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());

      if (!mounted) return;
      setState(() {
        _book = book;
        _questions = selectedQuestions;
        _sessionId = sessionId;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _loadError = '$error';
      });
    }
  }

  Future<void> _answerQuestion(List<String> responses, bool? isCorrect) async {
    if (_isSubmitted || _currentIndex >= _questions.length) return;
    final q = _questions[_currentIndex];

    setState(() {
      _answers[q.id] = UserAnswer(
        questionId: q.id,
        bookId: widget.bookId,
        responses: responses,
        isCorrect: isCorrect,
        answeredAt: DateTime.now().millisecondsSinceEpoch,
      );
    });

    try {
      await _answerRepo.saveUserAnswer(widget.bookId, q.id, _answers[q.id]!);
      if (_sessionId > 0) {
        await _sessionRepo.updateSessionProgress(
          _sessionId,
          _currentIndex,
          _questions.length,
          answersJson: _answersSnapshot(),
          elapsedSeconds: _elapsedSeconds,
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(context.l10n.answerSaveFailed),
          ),
        );
      }
    }
  }

  String _answersSnapshot() {
    return jsonEncode(
      _answers.values
          .map(
            (answer) => {
              'questionId': answer.questionId,
              'responses': answer.responses,
              'isCorrect': answer.isCorrect,
            },
          )
          .toList(),
    );
  }

  Future<void> _finishTest() async {
    final confirmed = await ConfirmationDialog.show(
      context: context,
      title: context.l10n.submitTest,
      message: context.l10n.submitTestMessage(
        _answers.length,
        _questions.length,
      ),
      confirmText: context.l10n.submit,
    );

    if (!confirmed || _isSubmitting) return;

    setState(() => _isSubmitting = true);
    try {
      await _resultRepo.persistTestResults(
        sessionId: _sessionId,
        bookId: widget.bookId,
        answers: _answers,
        currentIndex: _currentIndex,
        totalQuestions: _questions.length,
        elapsedSeconds: _elapsedSeconds,
      );
      _timer?.cancel();
      if (mounted) {
        setState(() {
          _isSubmitted = true;
          _isSubmitting = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isSubmitting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(context.l10n.resultsSaveFailed),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (_loadError != null) {
      return Scaffold(
        appBar: AppBar(title: Text(context.l10n.testTitle)),
        body: ErrorState(onRetry: _loadTest),
      );
    }

    if (_isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (_questions.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: Text(context.l10n.testTitle)),
        body: EmptyState(
          icon: Icons.quiz_rounded,
          title: context.l10n.notEnoughQuestions,
        ),
      );
    }

    if (_isSubmitted) {
      return _buildResultsView();
    }

    final total = _questions.length;
    final currentQ = _questions[_currentIndex];
    final currentAns = _answers[currentQ.id];
    final stem = currentQ.questionType == QuestionType.cloze
        ? ClozeTemplate.parse(currentQ.content).stemMarkdown
        : currentQ.content;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          '${_book?.displayName ?? context.l10n.testTitle} '
          '(${_currentIndex + 1}/$total)',
        ),
        actions: [
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                Formatters.formatSeconds(_elapsedSeconds),
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            key: AppKeys.testSubmitTopButton,
            onPressed: _isSubmitting ? null : _finishTest,
            child: _isSubmitting
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(context.l10n.submit),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        children: [
          LinearProgressIndicator(value: (_currentIndex + 1) / total),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  MarkdownView(
                    data: stem,
                    imageBasePath: _imageBasePath,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 20),
                  if (currentQ.choices.isEmpty)
                    ClozeInputView(
                      question: currentQ,
                      responses: currentAns?.responses ?? const [],
                      showAnswer: false,
                      onSubmit: (responses) => _answerQuestion(
                        responses,
                        currentQ.isCorrectResponse(responses),
                      ),
                    )
                  else
                    Column(
                      children: currentQ.choices.map((choice) {
                        final isSelected =
                            currentAns?.responses.contains(choice.key) ?? false;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: QuizChoiceCard(
                            key: AppKeys.quizChoiceCard(choice.key),
                            choice: choice,
                            isSelected: isSelected,
                            showAnswer: false,
                            isCorrectChoice: false,
                            imageBasePath: _imageBasePath,
                            onTap: () => _answerQuestion([
                              choice.key,
                            ], currentQ.isCorrectChoiceKey(choice.key)),
                          ),
                        );
                      }).toList(),
                    ),
                ],
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              border: Border(
                top: BorderSide(color: theme.colorScheme.outlineVariant),
              ),
            ),
            child: SafeArea(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  FilledButton.tonal(
                    key: AppKeys.testPrevButton,
                    onPressed: _currentIndex > 0
                        ? () => setState(() => _currentIndex--)
                        : null,
                    child: Text(context.l10n.previous),
                  ),
                  Text(context.l10n.questionAnsweredCount(_answers.length)),
                  FilledButton(
                    key: AppKeys.testNextButton,
                    onPressed: _isSubmitting
                        ? null
                        : (_currentIndex < total - 1
                              ? () => setState(() => _currentIndex++)
                              : _finishTest),
                    child: Text(
                      _currentIndex < total - 1
                          ? context.l10n.next
                          : context.l10n.submit,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResultsView() {
    final theme = Theme.of(context);
    final total = _questions.length;
    final correctCount = _answers.values
        .where((a) => a.isCorrect == true)
        .length;
    final wrongCount = _answers.values
        .where((a) => a.isCorrect == false)
        .length;
    final unanswered = total - _answers.length;
    final accuracy = total > 0 ? (correctCount / total * 100).round() : 0;

    return Scaffold(
      appBar: AppBar(
        title: Text(context.l10n.testResults),
        automaticallyImplyLeading: false,
      ),
      body: ListView(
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
                    Formatters.formatSeconds(_elapsedSeconds),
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
          ..._questions.asMap().entries.map((entry) {
            final idx = entry.key;
            final q = entry.value;
            final reviewStem = q.questionType == QuestionType.cloze
                ? ClozeTemplate.parse(q.content).stemMarkdown
                : q.content;
            final ans = _answers[q.id];
            final isCorrect = ans?.isCorrect == true;
            final isUnanswered = ans == null;

            return Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: ExpansionTile(
                leading: CircleAvatar(
                  radius: 14,
                  backgroundColor: isUnanswered
                      ? theme.colorScheme.surfaceContainerHighest
                      : (isCorrect
                            ? AppColors.successColor
                            : AppColors.errorColor),
                  child: Text(
                    '${idx + 1}',
                    style: TextStyle(
                      fontSize: 12,
                      color: isUnanswered
                          ? theme.colorScheme.onSurface
                          : Colors.white,
                    ),
                  ),
                ),
                title: Text(
                  reviewStem,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  isUnanswered
                      ? context.l10n.notAnsweredAnswer(q.answerLabel)
                      : context.l10n.yourAnswerCorrect(
                          ans.responseLabel,
                          q.answerLabel,
                        ),
                  style: TextStyle(
                    color: isCorrect
                        ? AppColors.successColor
                        : AppColors.errorColor,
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
                          data: q.content,
                          imageBasePath: _imageBasePath,
                        ),
                        if (q.explanation.isNotEmpty) ...[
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
                            data: q.explanation,
                            imageBasePath: _imageBasePath,
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            );
          }),
          const SizedBox(height: 20),
          FilledButton(
            key: AppKeys.testFinishButton,
            onPressed: () => Navigator.of(context).pop(),
            child: Text(context.l10n.backToBook),
          ),
        ],
      ),
    );
  }
}
