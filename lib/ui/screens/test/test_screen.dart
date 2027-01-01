import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_keys.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/database/app_database.dart';
import '../../../data/models/book.dart';
import '../../../data/models/practice_round.dart';
import '../../../data/models/practice_scope.dart';
import '../../../data/models/question.dart';
import '../../../data/repositories/book_repository.dart';
import '../../../data/repositories/review_repository.dart';
import '../../../data/repositories/settings_repository.dart';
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
import '../practice/components/tutor_sheet.dart';
import '../practice/practice_screen.dart';
import 'test_attempt.dart';
import 'test_result_view.dart';

/// Largest text scale applied to compact app-bar chrome (timer, Submit).
const double _chromeMaxTextScale = 1.5;

class TestScreen extends StatefulWidget {
  final int bookId;
  final String? nodeId;
  final int? questionCount;
  final int? resumeSessionId;
  final PackageService? packageService;

  const TestScreen({
    super.key,
    required this.bookId,
    this.nodeId,
    this.questionCount,
    this.resumeSessionId,
    this.packageService,
  });

  /// Starts or resumes a simulated test full-screen above the tab shell.
  static Future<void> open(
    BuildContext context, {
    required int bookId,
    String? nodeId,
    int? questionCount,
    int? resumeSessionId,
  }) {
    return Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        builder: (_) => TestScreen(
          bookId: bookId,
          nodeId: nodeId,
          questionCount: questionCount,
          resumeSessionId: resumeSessionId,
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
      ..add(IntProperty('resumeSessionId', resumeSessionId, defaultValue: null))
      ..add(IntProperty('questionCount', questionCount, defaultValue: null));
  }
}

class _TestScreenState extends State<TestScreen> with WidgetsBindingObserver {
  late final AppDatabase _database;
  late final PackageService _packageService;
  TutorSheetHost? _tutor;

  Book? _book;
  TestAttempt? _attempt;
  Set<int> _starredIds = {};
  final Set<int> _starring = {};
  bool _draftErrorVisible = false;
  String? _imageBasePath;
  Timer? _timer;
  Timer? _typing;
  final _seconds = ValueNotifier<int>(0);
  bool _isLoading = true;
  bool _failed = false;
  bool _isSubmitted = false;
  bool _saving = false;
  bool _confirming = false;

  @override
  void initState() {
    super.initState();
    _database = context.read<AppDatabase>();
    final paths = context.read<AppPaths>();
    _packageService =
        widget.packageService ??
        PackageService(
          paths: paths,
          database: _database,
          fileDialog: context.read<FileDialogPort>(),
        );
    WidgetsBinding.instance.addObserver(this);
    _loadTest();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_isSubmitted || _saving || _attempt == null) return;
    if (state == AppLifecycleState.resumed) {
      _startClock();
    } else if (_timer != null) {
      _stopClock();
      _saveDraft();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _typing?.cancel();
    _stopClock();
    _seconds.dispose();
    _tutor?.dispose();
    super.dispose();
  }

  void _startClock() {
    final state = WidgetsBinding.instance.lifecycleState;
    if (_timer != null ||
        (state != null && state != AppLifecycleState.resumed)) {
      return;
    }
    final attempt = _attempt!;
    attempt.resumeClock();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      // A timer tick must not rebuild the editor or typeset the question.
      _seconds.value = attempt.elapsedSeconds;
      // Bound the lost thinking time if the process is terminated abruptly.
      if (timer.tick % 15 == 0) _saveDraft();
    });
  }

  void _stopClock() {
    _attempt?.pauseClock();
    _timer?.cancel();
    _timer = null;
  }

  Future<void> _loadTest() async {
    setState(() {
      _isLoading = true;
      _failed = false;
    });
    try {
      final count =
          widget.questionCount ??
          context.read<SettingsRepository>().testQuestionCount;
      final book = await BookRepository(_database).getBookById(widget.bookId);
      if (book == null) {
        if (mounted) Navigator.of(context).pop();
        return;
      }
      final (imageBasePath, starredIds) = await (
        _packageService.getPackageImagePath(book.contentHash),
        ReviewRepository(_database).getStarredIds(book.id),
      ).wait;
      _imageBasePath = imageBasePath;
      if (!mounted) return;
      final id = widget.resumeSessionId;
      final attempt = id == null
          ? await TestAttempt.start(
              _database,
              bookId: book.id,
              nodeId: widget.nodeId,
              count: count,
            )
          : await TestAttempt.resume(
              _database,
              bookId: book.id,
              nodeId: widget.nodeId,
              sessionId: id,
            );
      if (!mounted) return;
      setState(() {
        _book = book;
        _attempt = attempt;
        _starredIds = starredIds;
        _isLoading = false;
      });
      if (attempt != null) {
        _seconds.value = attempt.elapsedSeconds;
        _startClock();
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _failed = true;
      });
    }
  }

  void _answerQuestion(Question question, List<String> responses) {
    final attempt = _attempt!;
    if (_isSubmitted ||
        _saving ||
        attempt.questions[attempt.index] != question) {
      return;
    }
    if (question.choices.isNotEmpty && !question.isMultiSelect) {
      context.confirmSelection();
    }
    setState(() => attempt.edit(responses));
    if (question.choices.isEmpty) {
      // Only disk I/O is debounced. Page changes and submission always see
      // the latest text, even while the keyboard is still open.
      _typing?.cancel();
      _typing = Timer(const Duration(milliseconds: 200), _saveDraft);
    } else {
      _saveDraft();
    }
  }

  Future<void> _saveDraft() async {
    _typing?.cancel();
    try {
      await _attempt!.save();
      if (mounted && _draftErrorVisible) {
        ScaffoldMessenger.of(context).removeCurrentSnackBar();
      }
    } catch (_) {
      if (!mounted || _saving || _draftErrorVisible) return;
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

  Future<void> _finishTest() => _confirmExit(submit: true);

  Future<void> _confirmExit({required bool submit}) async {
    if (_confirming || _saving || _isSubmitted) return;
    _confirming = true;
    final attempt = _attempt!;
    final l10n = context.l10n;
    final confirmed = await ConfirmationDialog.show(
      context: context,
      title: submit ? l10n.submitTest : l10n.pauseTestTitle,
      message: submit
          ? l10n.submitTestMessage(
              attempt.answers.length,
              attempt.questions.length,
            )
          : l10n.pauseTestMessage,
      confirmText: submit ? l10n.submit : l10n.saveAndExitTest,
    );
    _confirming = false;
    if (!mounted || !confirmed) return;

    setState(() => _saving = true);
    _typing?.cancel();
    _stopClock();
    if (_draftErrorVisible) {
      ScaffoldMessenger.of(context).removeCurrentSnackBar();
    }
    try {
      await attempt.save(submit: submit);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      _startClock();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            submit ? l10n.resultsSaveFailed : l10n.answerSaveFailed,
          ),
        ),
      );
      return;
    }
    if (!mounted) return;
    if (submit) {
      setState(() {
        _isSubmitted = true;
        _saving = false;
      });
    } else {
      Navigator.of(context).pop();
    }
  }

  Future<void> _toggleStar(Question question) async {
    if (_starring.contains(question.id)) return;
    final next = !_starredIds.contains(question.id);
    setState(() {
      _starring.add(question.id);
      if (next) {
        _starredIds.add(question.id);
      } else {
        _starredIds.remove(question.id);
      }
    });
    try {
      await ReviewRepository(_database)
          .setStarred(widget.bookId, question.id, next);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        if (next) {
          _starredIds.remove(question.id);
        } else {
          _starredIds.add(question.id);
        }
      });
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(context.l10n.libraryWriteError)));
    } finally {
      if (mounted) setState(() => _starring.remove(question.id));
    }
  }

  void _askAi(Question question) {
    final tutor = _tutor ??= TutorSheetHost(
      database: _database,
      settings: context.read<SettingsRepository>(),
    );
    tutor.open(
      context,
      question: question,
      answer: _attempt?.answers[question.id],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (_failed) {
      return Scaffold(
        appBar: AppBar(title: Text(context.l10n.testTitle)),
        body: ErrorState(onRetry: _loadTest),
      );
    }

    if (_isLoading) {
      return const PopScope<void>(
        canPop: false,
        child: Scaffold(body: Center(child: CircularProgressIndicator())),
      );
    }

    final attempt = _attempt;
    if (attempt == null) {
      return Scaffold(
        appBar: AppBar(title: Text(context.l10n.testTitle)),
        body: EmptyState(
          icon: AppIcons.questions,
          title: context.l10n.notEnoughQuestions,
        ),
      );
    }

    final questions = attempt.questions;
    final answers = attempt.answers;
    final currentIndex = attempt.index;
    if (_isSubmitted) {
      return Scaffold(
        appBar: AppBar(
          title: Text(context.l10n.testResults),
          automaticallyImplyLeading: false,
        ),
        body: TestResultView(
          questions: questions,
          answers: answers,
          elapsedSeconds: attempt.elapsedSeconds,
          imageBasePath: _imageBasePath,
          starredIds: _starredIds,
          onToggleStar: _toggleStar,
          onAskAi: _askAi,
          onPracticeMistakes: () {
            final wrongIds = [
              for (final q in questions)
                if (answers[q.id]?.isCorrect == false) q.id,
            ];
            if (wrongIds.isEmpty) return;
            Navigator.of(context).pushReplacement(
              MaterialPageRoute<void>(
                builder: (_) => PracticeScreen(
                  bookId: widget.bookId,
                  scope: QuestionIdsScope(wrongIds),
                  selectedOrigin: SelectedOrigin.testMistakes,
                ),
              ),
            );
          },
          onDone: () => Navigator.of(context).pop(),
        ),
      );
    }

    final total = questions.length;
    final currentQ = questions[currentIndex];
    final currentAns = answers[currentQ.id];
    final isLast = currentIndex == total - 1;
    final editing = MediaQuery.viewInsetsOf(context).bottom > 0;
    final ValueChanged<List<String>>? recordAnswer = _saving
        ? null
        : (responses) => _answerQuestion(currentQ, responses);

    return PopScope<void>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmExit(submit: false);
      },
      child: Scaffold(
        appBar: AppBar(
          leading: BackButton(
            key: AppKeys.testExitButton,
            onPressed: () => _confirmExit(submit: false),
          ),
          title: Text(
            _book?.displayName ?? context.l10n.testTitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          actions: [
            // Keep the map reachable while giving the editor the space
            // normally occupied by the progress panel.
            if (editing)
              IconButton(
                key: AppKeys.testQuestionMapButton,
                tooltip: context.l10n.questionMap,
                onPressed: _saving ? null : _openQuestionMap,
                icon: const Icon(AppIcons.overview),
              ),
            // App-bar chrome has a fixed width budget: cap its text scale so
            // the timer and Submit stay visible on compact phones. Question
            // content below still honours the learner's full text scale.
            MediaQuery.withClampedTextScaling(
              maxScaleFactor: _chromeMaxTextScale,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: ValueListenableBuilder<int>(
                  valueListenable: _seconds,
                  builder: (context, seconds, _) => Text(
                    Formatters.formatSeconds(seconds),
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 4),
            if (editing)
              IconButton(
                key: AppKeys.testSubmitTopButton,
                tooltip: context.l10n.submit,
                onPressed: _saving ? null : _finishTest,
                icon: const Icon(AppIcons.check),
              )
            else
              MediaQuery.withClampedTextScaling(
                maxScaleFactor: _chromeMaxTextScale,
                child: TextButton(
                  key: AppKeys.testSubmitTopButton,
                  onPressed: _saving ? null : _finishTest,
                  child: _saving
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
            if (!editing)
              InkWell(
                key: AppKeys.testQuestionMapButton,
                onTap: _saving ? null : _openQuestionMap,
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
                              '${currentIndex + 1} / $total',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            flex: 2,
                            child: Text(
                              context.l10n.questionAnsweredCount(
                                answers.length,
                              ),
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
                        value: answers.length / total,
                        semanticsLabel: context.l10n.questionAnsweredCount(
                          answers.length,
                        ),
                        minHeight: 6,
                        borderRadius: BorderRadius.circular(6),
                        stopIndicatorRadius: 0,
                        backgroundColor:
                            theme.colorScheme.surfaceContainerHighest,
                      ),
                    ],
                  ),
                ),
              ),
            Expanded(
              child: PracticeQuestionLayout(
                key: AppKeys.testQuestionBody(currentQ.id),
                hasChoices: currentQ.choices.isNotEmpty,
                reading: QuestionStem(
                  question: currentQ,
                  imageBasePath: _imageBasePath,
                ),
                questionBody: currentQ.choices.isEmpty
                    ? ClozeInputView(
                        question: currentQ,
                        responses: currentAns?.responses ?? const [],
                        showAnswer: false,
                        onDraftChanged: recordAnswer,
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
                          onPressed: !_saving && currentIndex > 0
                              ? () => _goTo(currentIndex - 1)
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
                          onPressed: _saving
                              ? null
                              : (isLast
                                    ? _finishTest
                                    : () => _goTo(currentIndex + 1)),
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
      ),
    );
  }

  void _goTo(int index) {
    final attempt = _attempt!;
    if (_saving ||
        _isSubmitted ||
        index < 0 ||
        index >= attempt.questions.length) {
      return;
    }
    setState(() => attempt.goTo(index));
    _saveDraft();
  }

  Future<void> _openQuestionMap() async {
    final attempt = _attempt!;
    final questions = attempt.questions;
    final currentIndex = attempt.index;
    final answers = attempt.answers;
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
                    context.l10n.questionAnsweredCount(answers.length),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final (index, q) in questions.indexed)
                        _QuestionMapCell(
                          key: AppKeys.testQuestionMapItem(index),
                          number: index + 1,
                          isAnswered: answers.containsKey(q.id),
                          isCurrent: index == currentIndex,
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
      label:
          '$number, ${isAnswered ? context.l10n.answered : context.l10n.unanswered}',
      excludeSemantics: true,
      onTap: onTap,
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
