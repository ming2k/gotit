import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_keys.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/database/app_database.dart';
import '../../../data/models/book.dart';
import '../../../data/models/practice_scope.dart';
import '../../../data/models/question.dart';
import '../../../data/models/question_type.dart';
import '../../../data/models/study_session.dart';
import '../../../data/models/test_snapshot.dart';
import '../../../data/models/user_answer.dart';
import '../../../data/repositories/book_repository.dart';
import '../../../data/repositories/question_repository.dart';
import '../../../data/repositories/settings_repository.dart';
import '../../../data/repositories/study_result_repository.dart';
import '../../../data/repositories/study_session_repository.dart';
import '../../../domain/import/cloze_template.dart';
import '../../../domain/services/package_service.dart';
import '../../../l10n/l10n.dart';
import '../../../platform/app_paths.dart';
import '../../../platform/file_dialog.dart';
import '../../common/confirmation_dialog.dart';
import '../../common/empty_state.dart';
import '../../common/error_state.dart';
import '../../common/markdown_view.dart';
import '../practice/components/choice_question_view.dart';
import '../practice/components/cloze_input_view.dart';
import '../practice/practice_screen.dart';
import 'test_result_view.dart';

class TestScreen extends StatefulWidget {
  final int bookId;
  final String? nodeId;
  final int? questionCount;
  final PackageService? packageService;

  const TestScreen({
    super.key,
    required this.bookId,
    this.nodeId,
    this.questionCount,
    this.packageService,
  });

  /// Pushes a new simulated test full-screen above the tab shell.
  static Future<void> open(
    BuildContext context, {
    required int bookId,
    String? nodeId,
    int? questionCount,
  }) {
    return Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        builder: (_) => TestScreen(
          bookId: bookId,
          nodeId: nodeId,
          questionCount: questionCount,
        ),
      ),
    );
  }

  @override
  State<TestScreen> createState() => _TestScreenState();
}

class _TestScreenState extends State<TestScreen> with WidgetsBindingObserver {
  late final BookRepository _bookRepo;
  late final QuestionRepository _questionRepo;
  late final StudySessionRepository _sessionRepo;
  late final StudyResultRepository _resultRepo;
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

      final rawPool = widget.nodeId != null
          ? await _questionRepo.getQuestionsByNode(widget.nodeId!)
          : await _questionRepo.getAnswerableQuestions(widget.bookId);

      final answerable =
          rawPool
              .where(
                (q) =>
                    q.isAnswerable && q.questionType != QuestionType.flashcard,
              )
              .toList()
            ..shuffle();

      if (answerable.isEmpty) {
        if (!mounted) return;
        setState(() {
          _book = book;
          _questions = const [];
          _isLoading = false;
        });
        return;
      }

      final requested = widget.questionCount ?? settings.testQuestionCount;
      final count = requested.clamp(1, answerable.length);
      final selectedQuestions = answerable.take(count).toList();

      final now = DateTime.now().millisecondsSinceEpoch;
      final sessionId = await _sessionRepo.saveSession(
        StudySession(
          bookId: widget.bookId,
          mode: StudySessionRepository.modeTest,
          startTime: now,
          lastActiveTime: now,
          currentIndex: 0,
          totalQuestions: selectedQuestions.length,
          nodeId: widget.nodeId,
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

    // Only the session snapshot is kept current; tests never mutate practice
    // progress (ADR-0018).
    try {
      await _sessionRepo.updateSessionProgress(
        _sessionId,
        _currentIndex,
        _questions.length,
        answersJson: TestSnapshot.encode(_questions, _answers),
        elapsedSeconds: _elapsedSeconds,
      );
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
        questions: _questions,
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

  List<int> _wrongQuestionIds() {
    return [
      for (final q in _questions)
        if (_answers[q.id]?.isCorrect == false) q.id,
    ];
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
      return Scaffold(
        appBar: AppBar(
          title: Text(context.l10n.testResults),
          automaticallyImplyLeading: false,
        ),
        body: TestResultView(
          questions: _questions,
          answers: _answers,
          elapsedSeconds: _elapsedSeconds,
          imageBasePath: _imageBasePath,
          onPracticeMistakes: () {
            final wrongIds = _wrongQuestionIds();
            if (wrongIds.isEmpty) return;
            Navigator.of(context).pushReplacement(
              MaterialPageRoute<void>(
                builder: (_) => PracticeScreen(
                  bookId: widget.bookId,
                  scope: QuestionIdsScope(wrongIds),
                ),
              ),
            );
          },
          onDone: () => Navigator.of(context).pop(),
        ),
      );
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
                    ChoiceQuestionView(
                      question: currentQ,
                      responses: currentAns?.responses ?? const [],
                      showAnswer: false,
                      imageBasePath: _imageBasePath,
                      onSubmit: (responses) => _answerQuestion(
                        responses,
                        currentQ.isCorrectResponse(responses),
                      ),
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
}
