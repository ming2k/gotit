import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:ezp/ezp.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_keys.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/database/app_database.dart';
import '../../../data/models/book.dart';
import '../../../data/models/practice_scope.dart';
import '../../../data/models/question.dart';
import '../../../data/models/study_session.dart';
import '../../../data/models/user_answer.dart';
import '../../../data/repositories/book_repository.dart';
import '../../../data/repositories/question_repository.dart';
import '../../../data/repositories/settings_repository.dart';
import '../../../data/repositories/study_session_repository.dart';
import '../../../domain/services/package_service.dart';
import '../../../l10n/l10n.dart';
import '../../../platform/app_paths.dart';
import '../../../platform/file_dialog.dart';
import '../../common/confirmation_dialog.dart';
import '../../common/empty_state.dart';
import '../../common/error_state.dart';
import '../../common/study_controls.dart';
import '../practice/components/choice_question_view.dart';
import '../practice/components/cloze_input_view.dart';
import '../practice/components/practice_question_layout.dart';
import '../practice/components/question_stem.dart';
import '../practice/practice_screen.dart';
import 'test_result_view.dart';

/// Largest text scale applied to compact app-bar chrome (timer, Submit).
const double _chromeMaxTextScale = 1.5;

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

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties
      ..add(IntProperty('bookId', bookId))
      ..add(StringProperty('nodeId', nodeId, defaultValue: null))
      ..add(IntProperty('questionCount', questionCount, defaultValue: null));
  }
}

class _TestScreenState extends State<TestScreen> with WidgetsBindingObserver {
  late final BookRepository _bookRepo;
  late final QuestionRepository _questionRepo;
  late final StudySessionRepository _sessionRepo;
  late final PackageService _packageService;

  Book? _book;
  List<Question> _questions = [];
  final Map<int, UserAnswer> _answers = {};
  Future<void> _pendingDraft = Future<void>.value();
  bool _draftErrorVisible = false;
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
    if (!mounted || _isSubmitted || _isSubmitting || _isLoading) return;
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
        paper: selectedQuestions,
      );

      if (!mounted) return;
      _startedAt = DateTime.now();
      _timer?.cancel();
      _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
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

  void _answerQuestion(Question question, List<String> responses) {
    if (_isSubmitted ||
        _isSubmitting ||
        _questions[_currentIndex] != question) {
      return;
    }
    // Multi-select already gives feedback on each toggle.
    if (!question.isMultiSelect) context.confirmSelection();
    setState(() {
      if (responses.isEmpty) {
        _answers.remove(question.id);
        return;
      }
      _answers[question.id] = UserAnswer(
        questionId: question.id,
        bookId: widget.bookId,
        responses: responses,
        isCorrect: question.isCorrectResponse(responses),
        answeredAt: DateTime.now().millisecondsSinceEpoch,
      );
    });

    _pendingDraft = _saveDraft();
  }

  // A failed draft must not prevent later edits or submission from saving.
  Future<void> _saveDraft() async {
    try {
      await _saveSnapshot(submit: false);
      if (mounted && _draftErrorVisible) {
        ScaffoldMessenger.of(context).removeCurrentSnackBar();
      }
    } catch (_) {
      if (!mounted || _isSubmitting || _draftErrorVisible) return;
      _draftErrorVisible = true;
      final error = ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(context.l10n.answerSaveFailed),
        ),
      );
      unawaited(error.closed.then((_) => _draftErrorVisible = false));
    }
  }

  Future<void> _saveSnapshot({required bool submit}) {
    // Capture before yielding. Rapid toggles and submission write in order,
    // even if the learner immediately changes pages.
    final bookId = widget.bookId;
    final answers = Map.of(_answers);
    final index = _currentIndex;
    final elapsed = _elapsedSeconds;
    return _pendingDraft.then(
      (_) => _sessionRepo.saveTestSnapshot(
        sessionId: _sessionId,
        bookId: bookId,
        answers: answers,
        currentIndex: index,
        elapsedSeconds: elapsed,
        submit: submit,
      ),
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

    if (!mounted || !confirmed || _isSubmitting || _isSubmitted) return;

    setState(() => _isSubmitting = true);
    if (_draftErrorVisible) {
      ScaffoldMessenger.of(context).removeCurrentSnackBar();
    }
    try {
      await _saveSnapshot(submit: true);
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
          icon: AppIcons.questions,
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
    final isLast = _currentIndex == total - 1;
    final ValueChanged<List<String>>? recordAnswer = _isSubmitting
        ? null
        : (responses) => _answerQuestion(currentQ, responses);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _book?.displayName ?? context.l10n.testTitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          // App-bar chrome has a fixed width budget: cap its text scale so
          // the timer and Submit stay visible on compact phones. Question
          // content below still honours the learner's full text scale.
          MediaQuery.withClampedTextScaling(
            maxScaleFactor: _chromeMaxTextScale,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                Formatters.formatSeconds(_elapsedSeconds),
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          MediaQuery.withClampedTextScaling(
            maxScaleFactor: _chromeMaxTextScale,
            child: TextButton(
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
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        children: [
          InkWell(
            key: AppKeys.testQuestionMapButton,
            onTap: _openQuestionMap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
              child: Column(
                children: [
                  Row(
                    children: [
                      Icon(
                        AppIcons.overview,
                        size: AppIconSize.action,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${_currentIndex + 1} / $total',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: Text(
                          context.l10n.questionAnsweredCount(_answers.length),
                          textAlign: TextAlign.end,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      const SizedBox(width: 2),
                      Icon(
                        AppIcons.expand,
                        size: AppIconSize.inline,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  LinearProgressIndicator(
                    value: _answers.length / total,
                    semanticsLabel: context.l10n.questionAnsweredCount(
                      _answers.length,
                    ),
                    minHeight: 6,
                    borderRadius: BorderRadius.circular(6),
                    stopIndicatorRadius: 0,
                    backgroundColor: theme.colorScheme.surfaceContainerHighest,
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: PracticeQuestionLayout(
              key: AppKeys.testQuestionBody(currentQ.id),
              lowerChoices: currentQ.choices.isNotEmpty,
              reading: QuestionStem(
                question: currentQ,
                imageBasePath: _imageBasePath,
              ),
              questionBody: currentQ.choices.isEmpty
                  ? ClozeInputView(
                      question: currentQ,
                      responses: currentAns?.responses ?? const [],
                      showAnswer: false,
                      onSubmit: recordAnswer,
                    )
                  : ChoiceQuestionView(
                      question: currentQ,
                      responses: currentAns?.responses ?? const [],
                      showAnswer: false,
                      showSubmitButton: false,
                      onSelectionChanged: context.confirmSelection,
                      onDraftChanged: currentQ.isMultiSelect
                          ? recordAnswer
                          : null,
                      imageBasePath: _imageBasePath,
                      onSubmit: recordAnswer,
                    ),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              border: Border(
                top: BorderSide(color: theme.colorScheme.outlineVariant),
              ),
            ),
            child: SafeArea(
              top: false,
              minimum: const EdgeInsets.only(bottom: 12),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        key: AppKeys.testPrevButton,
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(52),
                        ),
                        onPressed: _currentIndex > 0
                            ? () => _goTo(_currentIndex - 1)
                            : null,
                        child: Text(context.l10n.previous),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(
                        key: AppKeys.testNextButton,
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(52),
                        ),
                        onPressed: _isSubmitting
                            ? null
                            : (isLast
                                  ? _finishTest
                                  : () => _goTo(_currentIndex + 1)),
                        child: Text(
                          isLast ? context.l10n.submit : context.l10n.next,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _goTo(int index) {
    if (_isSubmitting ||
        _isSubmitted ||
        index < 0 ||
        index >= _questions.length) {
      return;
    }
    setState(() => _currentIndex = index);
  }

  Future<void> _openQuestionMap() async {
    final selected = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) {
        final theme = Theme.of(sheetContext);
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.6,
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.l10n.questionMap,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    context.l10n.questionAnsweredCount(_answers.length),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final (index, q) in _questions.indexed)
                        _QuestionMapCell(
                          key: AppKeys.testQuestionMapItem(index),
                          number: index + 1,
                          isAnswered: _answers.containsKey(q.id),
                          isCurrent: index == _currentIndex,
                          onTap: () => Navigator.of(sheetContext).pop(index),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
    if (selected != null && mounted) _goTo(selected);
  }
}

class _QuestionMapCell extends StatelessWidget {
  final int number;
  final bool isAnswered;
  final bool isCurrent;
  final VoidCallback onTap;

  const _QuestionMapCell({
    super.key,
    required this.number,
    required this.isAnswered,
    required this.isCurrent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final background = isAnswered
        ? scheme.primaryContainer
        : scheme.surfaceContainerLow;
    final foreground = isAnswered
        ? scheme.onPrimaryContainer
        : scheme.onSurfaceVariant;

    return Semantics(
      button: true,
      selected: isCurrent,
      child: Material(
        color: background,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(
            color: isCurrent
                ? scheme.primary
                : scheme.outlineVariant.withValues(alpha: 0.6),
            width: isCurrent ? 2 : 0.8,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            child: Center(
              widthFactor: 1.2,
              heightFactor: 1.2,
              child: Text(
                '$number',
                style: TextStyle(
                  color: foreground,
                  fontWeight: isCurrent ? FontWeight.bold : FontWeight.w500,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
