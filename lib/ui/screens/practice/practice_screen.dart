import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:confetti/confetti.dart';
import 'package:ezp/ezp.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/config/app_environment.dart';
import '../../../core/constants/app_keys.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/database/app_database.dart';
import '../../../data/models/book.dart';
import '../../../data/models/haptic_mode.dart';
import '../../../data/models/node.dart';
import '../../../data/models/practice_scope.dart';
import '../../../data/models/question.dart';
import '../../../data/models/study_session.dart';
import '../../../data/models/user_answer.dart';
import '../../../data/repositories/book_repository.dart';
import '../../../data/repositories/chat_repository.dart';
import '../../../data/repositories/node_repository.dart';
import '../../../data/repositories/question_repository.dart';
import '../../../data/repositories/review_repository.dart';
import '../../../data/repositories/settings_repository.dart';
import '../../../data/repositories/study_session_repository.dart';
import '../../../data/repositories/user_answer_repository.dart';
import '../../../domain/services/ai_service.dart';
import '../../../domain/services/feedback_service.dart';
import '../../../domain/services/package_service.dart';
import '../../../l10n/l10n.dart';
import '../../../platform/app_capabilities.dart';
import '../../../platform/app_paths.dart';
import '../../../platform/file_dialog.dart';
import '../../common/dopamine_progress_bar.dart';
import '../../common/empty_state.dart';
import '../../common/error_state.dart';
import '../../common/markdown_view.dart';
import 'ai_chat_controller.dart';
import 'components/ai_chat_drawer.dart';
import 'components/choice_question_view.dart';
import 'components/cloze_input_view.dart';
import 'components/flashcard_view.dart';
import 'components/node_picker_sheet.dart';
import 'components/overview_sheet.dart';

class PracticeScreen extends StatefulWidget {
  final int bookId;
  final PracticeScope scope;
  final String mode; // 'Practice' or 'Preview'
  final FeedbackService? feedbackService;

  const PracticeScreen({
    super.key,
    required this.bookId,
    this.scope = const BookScope(),
    this.mode = StudySessionRepository.modePractice,
    this.feedbackService,
  });

  /// Pushes practice full-screen above the tab shell and completes when the
  /// learner leaves it, so callers can refresh.
  static Future<void> open(
    BuildContext context, {
    required int bookId,
    PracticeScope scope = const BookScope(),
    String mode = StudySessionRepository.modePractice,
  }) {
    return Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            PracticeScreen(bookId: bookId, scope: scope, mode: mode),
      ),
    );
  }

  @override
  State<PracticeScreen> createState() => _PracticeScreenState();

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties
      ..add(IntProperty('bookId', bookId))
      ..add(DiagnosticsProperty<PracticeScope>('scope', scope))
      ..add(StringProperty('mode', mode));
  }
}

class _PracticeScreenState extends State<PracticeScreen> {
  late final BookRepository _bookRepo;
  late final NodeRepository _nodeRepo;
  late final QuestionRepository _questionRepo;
  late final ReviewRepository _reviewRepo;
  late final StudySessionRepository _sessionRepo;
  late final UserAnswerRepository _answerRepo;
  late final ChatRepository _chatRepo;
  late final PackageService _packageService;

  late final FeedbackService _feedbackService;
  late final AppLifecycleListener _lifecycle;
  int _confettiBurst = 0;
  ConfettiController _confettiController = ConfettiController(
    duration: const Duration(seconds: 2),
  );
  late PageController _pageController;
  late final AiService _aiService;
  final _chats = <int, AiChatController>{};
  Timer? _autoAdvanceTimer;

  Book? _book;
  List<Node> _nodes = [];
  List<Question> _questions = [];
  Map<int, UserAnswer> _userAnswers = {};
  Set<int> _starred = {};
  // Reset deletes the saved answer. Remember only pending retries on this screen.
  final _retryingMistakes = <int>{};
  // Rebuild only the reset page, including any unsubmitted choices or text.
  final _resetCounts = <int, int>{};

  late PracticeScope _scope = widget.scope;
  int _currentIndex = 0;
  bool _manualExplanationRequested = false;
  int _sessionId = -1;
  String? _imageBasePath;
  bool _isLoading = true;
  bool _isSubmitting = false;
  String? _loadError;

  bool get isPreview => widget.mode == StudySessionRepository.modePreview;

  @override
  void initState() {
    super.initState();
    final database = context.read<AppDatabase>();
    final paths = context.read<AppPaths>();
    _bookRepo = BookRepository(database);
    _nodeRepo = NodeRepository(database);
    _questionRepo = QuestionRepository(database);
    _reviewRepo = ReviewRepository(database, _questionRepo);
    _sessionRepo = StudySessionRepository(database);
    _answerRepo = UserAnswerRepository(database);
    final settings = context.read<SettingsRepository>();
    final tutor = context.read<AppEnvironment?>()?.practiceTutorFactory?.call(
      settings,
    );
    _chatRepo = tutor?.repository ?? ChatRepository(database);
    _aiService = tutor?.service ?? AiService(settings);
    _packageService = PackageService(
      paths: paths,
      database: database,
      fileDialog: context.read<FileDialogPort>(),
    );
    _pageController = PageController();
    _feedbackService = widget.feedbackService ?? FeedbackService();
    _lifecycle = AppLifecycleListener(
      onInactive: _feedbackService.cancelPulses,
    );
    if (context.read<AppCapabilities>().desktopWindow) {
      HardwareKeyboard.instance.addHandler(_handleDesktopShortcut);
    }

    _feedbackService
      ..soundEnabled = settings.soundEffects
      ..hapticMode = context.read<AppCapabilities>().haptics
          ? settings.hapticMode
          : HapticMode.off
      ..continuousFeedback = settings.continuousFeedback;

    _loadData();
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleDesktopShortcut);
    _autoAdvanceTimer?.cancel();
    _confettiController.dispose();
    _pageController.dispose();
    _lifecycle.dispose();
    _feedbackService.dispose();
    for (final chat in _chats.values) {
      chat.dispose();
    }
    _aiService.dispose();
    super.dispose();
  }

  /// Desktop keyboard affordances: arrows navigate, Space reveals a
  /// flashcard, Escape leaves the session.
  ///
  /// Text-entry questions keep their native caret behavior: arrows and Space
  /// are ignored for fill-in-the-blank and cloze so typing never jumps pages.
  bool _handleDesktopShortcut(KeyEvent event) {
    if (event is! KeyDownEvent || !mounted || _isLoading) return false;
    if (_questions.isEmpty || _currentIndex >= _questions.length) return false;
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) return false;

    final key = event.logicalKey;
    final question = _questions[_currentIndex];
    final isTextEntry =
        question.questionType == QuestionType.fillBlank ||
        question.questionType == QuestionType.cloze;

    if (key == LogicalKeyboardKey.escape) {
      Navigator.of(context).maybePop();
      return true;
    }

    if (key == LogicalKeyboardKey.space &&
        question.questionType == QuestionType.flashcard) {
      if (_userAnswers[question.id] == null) {
        _submit(const [], null);
        return true;
      }
      return false;
    }

    if (isTextEntry) return false;

    if (key == LogicalKeyboardKey.arrowRight) {
      if (_currentIndex < _questions.length - 1) {
        _goToQuestion(_currentIndex + 1);
      }
      return true;
    }
    if (key == LogicalKeyboardKey.arrowLeft) {
      if (_currentIndex > 0) {
        _goToQuestion(_currentIndex - 1);
      }
      return true;
    }
    return false;
  }

  Future<List<Question>> _loadQuestionsInOrder(List<int> ids) async {
    if (ids.isEmpty) return const [];
    final byId = {
      for (final q in await _questionRepo.getQuestionsByIds(ids)) q.id: q,
    };
    return [for (final id in ids) ?byId[id]];
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final book = await _bookRepo.getBookById(widget.bookId);
      if (book == null) {
        if (mounted) Navigator.of(context).pop();
        return;
      }

      final questionsFuture = switch (_scope) {
        BookScope() => _questionRepo.getQuestions(widget.bookId),
        ChapterScope(:final nodeId) => _questionRepo.getQuestionsByNode(nodeId),
        ReviewScope(:final set) => _reviewRepo.getQuestions(widget.bookId, set),
        QuestionIdsScope(:final questionIds) => _loadQuestionsInOrder(
          questionIds,
        ),
      };

      final imagePathFuture = _packageService.getPackageImagePath(
        book.contentHash,
      );
      final nodesFuture = _nodeRepo.getNodes(widget.bookId);
      final answersFuture = _answerRepo.getUserAnswers(widget.bookId);
      final starredFuture = _reviewRepo.getStarredIds(widget.bookId);
      final tracksSession = !isPreview && _scope.isResumable;
      final sessionFuture = tracksSession
          ? _sessionRepo.findActive(
              widget.bookId,
              widget.mode,
              nodeId: _scope.nodeId,
            )
          : Future<StudySession?>.value();

      final results = await Future.wait<Object?>([
        imagePathFuture,
        nodesFuture,
        questionsFuture,
        answersFuture,
        starredFuture,
        sessionFuture,
      ]);

      _imageBasePath = results[0] as String?;
      final nodes = results[1] as List<Node>;
      final questions = results[2] as List<Question>;
      final answers = results[3] as Map<int, UserAnswer>;
      final starred = results[4] as Set<int>;
      final existing = results[5] as StudySession?;

      // Filter out passage parents that don't have answerable content directly
      final answerableQuestions = questions
          .where((q) => q.isAnswerable || q.choices.isNotEmpty)
          .toList();

      // Resume the session of this scope, or start one. Review scopes are
      // captured snapshots and never persisted (ADR-0017 §2.2).
      int startIndex = 0;
      _sessionId = -1;
      if (tracksSession) {
        if (existing != null &&
            existing.totalQuestions == answerableQuestions.length) {
          _sessionId = existing.id;
          startIndex = existing.currentIndex.clamp(
            0,
            (answerableQuestions.length - 1).clamp(0, 999999),
          );
          unawaited(
            _sessionRepo.updatePracticePosition(
              existing.id,
              startIndex,
              answerableQuestions.length,
            ),
          );
        } else {
          final now = DateTime.now().millisecondsSinceEpoch;
          _sessionId = await _sessionRepo.saveSession(
            StudySession(
              bookId: widget.bookId,
              mode: widget.mode,
              startTime: now,
              lastActiveTime: now,
              currentIndex: 0,
              totalQuestions: answerableQuestions.length,
              nodeId: _scope.nodeId,
            ),
          );
        }
      }

      _currentIndex = startIndex;
      _pageController.dispose();
      _pageController = PageController(initialPage: startIndex);

      if (!mounted) return;
      setState(() {
        _book = book;
        _nodes = nodes;
        _questions = answerableQuestions;
        _userAnswers = answers;
        _starred = starred;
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

  Future<void> _saveSessionProgress(int index) async {
    if (_sessionId <= 0 || isPreview) return;
    await _sessionRepo.updatePracticePosition(
      _sessionId,
      index,
      _questions.length,
    );
  }

  void _goToQuestion(int index) {
    if (index < 0 || index >= _questions.length) return;
    _autoAdvanceTimer?.cancel();
    _feedbackService.cancelPulses();
    _pageController.animateToPage(
      index,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _submit(List<String> responses, bool? isCorrect) async {
    if (_isSubmitting || _currentIndex >= _questions.length) return;
    setState(() => _isSubmitting = true);
    try {
      final q = _questions[_currentIndex];

      final answer = UserAnswer(
        questionId: q.id,
        bookId: widget.bookId,
        responses: responses,
        isCorrect: isCorrect,
        answeredAt: DateTime.now().millisecondsSinceEpoch,
      );

      // Save locally
      setState(() {
        _userAnswers[q.id] = answer;
      });

      if (isCorrect != null) {
        final retry = _retryingMistakes.remove(q.id);
        _feedbackService.grade(
          correct: isCorrect,
          recovered: retry && isCorrect,
        );
      }

      // Save database
      await _answerRepo.saveUserAnswer(widget.bookId, q.id, answer);
      unawaited(_saveSessionProgress(_currentIndex));

      if (isCorrect == null) return;

      if (!mounted ||
          _currentIndex >= _questions.length ||
          _questions[_currentIndex].id != q.id) {
        return;
      }
      if (isCorrect) {
        final settings = context.read<SettingsRepository>();
        // Honour the OS "reduce motion" setting (ADR-0010): the celebration
        // is decorative, so it is skipped rather than slowed down.
        if (settings.confettiEffect &&
            !MediaQuery.disableAnimationsOf(context)) {
          // The initial burst requires an empty emitter, even when the
          // previous answer's particles are still falling.
          final previous = _confettiController;
          setState(() {
            _confettiBurst++;
            _confettiController = ConfettiController(
              duration: previous.duration,
            )..play();
          });
          previous.dispose();
        }

        if (settings.autoAdvance && _currentIndex < _questions.length - 1) {
          _autoAdvanceTimer?.cancel();
          _autoAdvanceTimer = Timer(const Duration(milliseconds: 900), () {
            if (mounted && _currentIndex < _questions.length - 1) {
              _goToQuestion(_currentIndex + 1);
            }
          });
        }
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _toggleStar() async {
    if (_currentIndex >= _questions.length) return;
    final q = _questions[_currentIndex];
    final starred = !_starred.contains(q.id);

    setState(() {
      if (starred) {
        _starred.add(q.id);
      } else {
        _starred.remove(q.id);
      }
    });

    _feedbackService.selection();
    await _reviewRepo.setStarred(widget.bookId, q.id, starred);
  }

  Future<void> _resetCurrentQuestion() async {
    if (isPreview || _isSubmitting || _currentIndex >= _questions.length) {
      return;
    }
    final id = _questions[_currentIndex].id;
    _autoAdvanceTimer?.cancel();
    _feedbackService.cancelPulses();
    _confettiController.stop();
    if (_userAnswers[id]?.isCorrect == false) _retryingMistakes.add(id);
    final hadAnswer = _userAnswers.containsKey(id);
    setState(() {
      _manualExplanationRequested = false;
      _userAnswers.remove(id);
      _resetCounts[id] = (_resetCounts[id] ?? 0) + 1;
    });
    if (hadAnswer) await _answerRepo.clearAnswer(id);
  }

  QuestionStatus _getQuestionStatus(int index) {
    if (index < 0 || index >= _questions.length) {
      return QuestionStatus.unanswered;
    }
    final q = _questions[index];
    if (_starred.contains(q.id)) return QuestionStatus.starred;
    final answer = _userAnswers[q.id];
    if (answer == null) return QuestionStatus.unanswered;
    return answer.isCorrect == true
        ? QuestionStatus.correct
        : QuestionStatus.wrong;
  }

  void _openAiChat() {
    if (_questions.isEmpty || _currentIndex >= _questions.length) return;
    final q = _questions[_currentIndex];

    final chat = _chats.putIfAbsent(
      q.id,
      () => AiChatController(q, _chatRepo, _aiService),
    );

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AiChatDrawer(controller: chat),
    );
  }

  void _openNodePicker() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => NodePickerSheet(
        nodes: _nodes,
        currentPartitionId: _scope.nodeId ?? 'all',
        onNodeSelected: (nodeId) => _switchScope(
          nodeId == 'all' ? const BookScope() : ChapterScope(nodeId),
        ),
      ),
    );
  }

  /// Leaves the current scope's session untouched and opens [scope]'s own,
  /// so picking a chapter never overwrites whole-book progress.
  void _switchScope(PracticeScope scope) {
    if (scope == _scope) return;
    _autoAdvanceTimer?.cancel();
    _feedbackService.cancelPulses();
    _scope = scope;
    _loadData();
  }

  void _openOverview() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => OverviewSheet(
        totalQuestions: _questions.length,
        currentIndex: _currentIndex,
        getStatus: _getQuestionStatus,
        onSelectQuestion: (idx) {
          _goToQuestion(idx);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settings = context.watch<SettingsRepository>();

    if (_loadError != null) {
      return Scaffold(
        appBar: AppBar(title: Text(_book?.displayName ?? context.l10n.quiz)),
        body: ErrorState(onRetry: _loadData),
      );
    }

    if (_isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (_questions.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: Text(_book?.displayName ?? context.l10n.quiz)),
        body: EmptyState(
          icon: Icons.quiz_rounded,
          title: context.l10n.noQuestionsSection,
          message: context.l10n.noQuestionsMessage,
        ),
      );
    }

    final total = _questions.length;
    final progress = total > 0 ? (_currentIndex + 1) / total : 0.0;
    return Scaffold(
      appBar: AppBar(
        title: Text('${_currentIndex + 1} / $total'),
        actions: [
          if (_scope.isResumable)
            IconButton(
              key: AppKeys.practiceChaptersButton,
              icon: const Icon(Icons.toc_rounded),
              tooltip: context.l10n.chapters,
              onPressed: _openNodePicker,
            ),
          IconButton(
            key: AppKeys.practiceOverviewButton,
            icon: const Icon(Icons.grid_view_rounded),
            tooltip: context.l10n.overview,
            onPressed: _openOverview,
          ),
          if (!isPreview)
            IconButton(
              key: AppKeys.practiceResetButton,
              icon: const Icon(Icons.refresh_rounded),
              color: theme.colorScheme.primary,
              tooltip: context.l10n.resetThisQuestion,
              onPressed: _isSubmitting ? null : _resetCurrentQuestion,
            ),
        ],
      ),
      body: Stack(
        children: [
          Column(
            children: [
              if (settings.showPracticeProgress)
                DopamineProgressBar(progress: progress),
              Expanded(
                child: PageView.builder(
                  controller: _pageController,
                  itemCount: _questions.length,
                  onPageChanged: (index) {
                    _autoAdvanceTimer?.cancel();
                    _feedbackService.cancelPulses();
                    setState(() {
                      _currentIndex = index;
                      _manualExplanationRequested = false;
                    });
                    _saveSessionProgress(index);
                  },
                  itemBuilder: (context, index) {
                    final q = _questions[index];
                    final userAnswer = _userAnswers[q.id];
                    final hasAnswered = userAnswer != null;
                    final showAnswer = isPreview || hasAnswered;
                    final stem = q.displayStem;

                    return SingleChildScrollView(
                      key: AppKeys.practicePage(
                        '${q.id}_${_resetCounts[q.id] ?? 0}',
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Passage Context if present
                          if (q.parentContent != null &&
                              q.parentContent!.isNotEmpty) ...[
                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.surfaceContainerLow,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: theme.colorScheme.outlineVariant
                                      .withValues(alpha: 0.5),
                                ),
                              ),
                              child: MarkdownView(
                                data: q.displayPassage!,
                                imageBasePath: _imageBasePath,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                  height: 1.5,
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),
                            const Divider(height: 1),
                            const SizedBox(height: 16),
                          ],

                          // Question Stem
                          if (q.questionType != QuestionType.flashcard) ...[
                            MarkdownView(
                              data: stem,
                              imageBasePath: _imageBasePath,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontSize: 17,
                                fontWeight: FontWeight.w600,
                                height: 1.5,
                              ),
                            ),
                            const SizedBox(height: 20),
                          ],

                          // Interactive question body
                          _buildQuestionBody(q, userAnswer, showAnswer),

                          // Explanation section
                          if (showAnswer &&
                              q.questionType != QuestionType.flashcard)
                            _buildExplanationWrapper(q, settings.showAnalysis),

                          const SizedBox(height: 60),
                        ],
                      ),
                    );
                  },
                ),
              ),
              _buildBottomControls(),
            ],
          ),
          // Decorative confetti overlay: never intercepts taps and is hidden
          // from assistive technologies.
          IgnorePointer(
            child: ExcludeSemantics(
              child: Align(
                key: AppKeys.practiceConfettiBurst(_confettiBurst),
                alignment: Alignment.topCenter,
                child: ConfettiWidget(
                  key: AppKeys.practiceConfetti,
                  confettiController: _confettiController,
                  blastDirectionality: BlastDirectionality.explosive,
                  shouldLoop: false,
                  // Emit only the initial batch, with no random follow-ups.
                  emissionFrequency: 0,
                  numberOfParticles: 25,
                  gravity: 0.3,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuestionBody(
    Question q,
    UserAnswer? userAnswer,
    bool showAnswer,
  ) {
    if (q.questionType == QuestionType.flashcard) {
      return FlashcardView(
        question: q,
        revealed: showAnswer,
        imageBasePath: _imageBasePath,
        onReveal: () => _submit(const [], null),
      );
    }

    if (q.choices.isEmpty) {
      return ClozeInputView(
        question: q,
        responses: userAnswer?.responses ?? const [],
        showAnswer: showAnswer,
        onSubmit: (responses) =>
            _submit(responses, q.isCorrectResponse(responses)),
      );
    }

    return ChoiceQuestionView(
      question: q,
      responses: userAnswer?.responses ?? const [],
      showAnswer: showAnswer,
      imageBasePath: _imageBasePath,
      onSelectionChanged: _feedbackService.selection,
      onSubmit: isPreview
          ? null
          : (responses) => _submit(responses, q.isCorrectResponse(responses)),
    );
  }

  Widget _buildExplanationWrapper(Question q, bool autoShow) {
    if (autoShow || _manualExplanationRequested) {
      return _buildExplanationSection(q);
    }
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Center(
        child: OutlinedButton.icon(
          key: AppKeys.practiceShowExplanationButton,
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          onPressed: () {
            setState(() => _manualExplanationRequested = true);
          },
          icon: const Icon(Icons.lightbulb_rounded, size: 18),
          label: Text(context.l10n.showExplanationAnalysis),
        ),
      ),
    );
  }

  Widget _buildExplanationSection(Question q) {
    final theme = Theme.of(context);
    final hasExplanation = q.explanation.trim().isNotEmpty;

    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.l10n.explanation,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            if (hasExplanation) ...[
              const SizedBox(height: 10),
              MarkdownView(
                data: q.explanation,
                imageBasePath: _imageBasePath,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  height: 1.5,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildBottomControls() {
    final theme = Theme.of(context);
    final isFirst = _currentIndex == 0;
    final isLast = _currentIndex == _questions.length - 1;
    final isStarred = _starred.contains(_questions[_currentIndex].id);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(
          top: BorderSide(color: theme.colorScheme.outlineVariant, width: 0.8),
        ),
      ),
      child: SafeArea(
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            IconButton(
              key: AppKeys.practiceStarButton,
              icon: Icon(
                isStarred ? Icons.star_rounded : Icons.star_border_rounded,
                color: isStarred ? AppColors.warningColor : null,
              ),
              tooltip: isStarred ? context.l10n.unstar : context.l10n.star,
              onPressed: _toggleStar,
            ),
            Row(
              children: [
                IconButton(
                  key: AppKeys.practicePrevButton,
                  onPressed: isFirst
                      ? null
                      : () => _goToQuestion(_currentIndex - 1),
                  icon: const Icon(Icons.chevron_left_rounded, size: 28),
                ),
                const SizedBox(width: 4),
                IconButton(
                  key: AppKeys.practiceNextButton,
                  onPressed: isLast
                      ? null
                      : () => _goToQuestion(_currentIndex + 1),
                  icon: const Icon(Icons.chevron_right_rounded, size: 28),
                ),
              ],
            ),
            IconButton(
              key: AppKeys.practiceAskAiButton,
              icon: const Icon(Icons.auto_awesome_rounded),
              tooltip: context.l10n.aiTutor,
              onPressed: _openAiChat,
            ),
          ],
        ),
      ),
    );
  }
}
