import 'dart:async';

import 'package:confetti/confetti.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_keys.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/database/app_database.dart';
import '../../../data/models/book.dart';
import '../../../data/models/collection.dart';
import '../../../data/models/node.dart';
import '../../../data/models/question.dart';
import '../../../data/models/question_type.dart';
import '../../../data/models/srs_state.dart';
import '../../../data/models/study_session.dart';
import '../../../data/models/user_answer.dart';
import '../../../data/repositories/book_repository.dart';
import '../../../data/repositories/chat_repository.dart';
import '../../../data/repositories/collection_repository.dart';
import '../../../data/repositories/node_repository.dart';
import '../../../data/repositories/question_repository.dart';
import '../../../data/repositories/settings_repository.dart';
import '../../../data/repositories/srs_repository.dart';
import '../../../data/repositories/study_session_repository.dart';
import '../../../data/repositories/user_answer_repository.dart';
import '../../../domain/import/cloze_template.dart';
import '../../../domain/services/ai_service.dart';
import '../../../domain/services/feedback_service.dart';
import '../../../domain/services/package_service.dart';
import '../../../l10n/l10n.dart';
import '../../../platform/app_capabilities.dart';
import '../../../platform/app_paths.dart';
import '../../../platform/file_dialog.dart';
import '../../common/confirmation_dialog.dart';
import '../../common/dopamine_progress_bar.dart';
import '../../common/empty_state.dart';
import '../../common/error_state.dart';
import '../../common/markdown_view.dart';
import 'components/ai_chat_drawer.dart';
import 'components/cloze_input_view.dart';
import 'components/collection_picker_sheet.dart';
import 'components/flashcard_view.dart';
import 'components/node_picker_sheet.dart';
import 'components/overview_sheet.dart';
import 'components/quiz_choice_card.dart';

class PracticeScreen extends StatefulWidget {
  final int bookId;
  final String? nodeId;
  final int? collectionId;
  final String mode; // 'Practice' or 'Preview'
  final FeedbackService? feedbackService;

  const PracticeScreen({
    super.key,
    required this.bookId,
    this.nodeId,
    this.collectionId,
    this.mode = 'Practice',
    this.feedbackService,
  });

  @override
  State<PracticeScreen> createState() => _PracticeScreenState();
}

class _PracticeScreenState extends State<PracticeScreen> {
  late final BookRepository _bookRepo;
  late final NodeRepository _nodeRepo;
  late final QuestionRepository _questionRepo;
  late final CollectionRepository _collectionRepo;
  late final StudySessionRepository _sessionRepo;
  late final SrsRepository _srsRepo;
  late final UserAnswerRepository _answerRepo;
  late final ChatRepository _chatRepo;
  late final PackageService _packageService;

  late FeedbackService _feedbackService;
  late ConfettiController _confettiController;
  late PageController _pageController;
  late final AiService _aiService;
  Timer? _autoAdvanceTimer;

  Book? _book;
  List<Node> _nodes = [];
  List<Question> _questions = [];
  Map<int, UserAnswer> _userAnswers = {};
  Set<int> _markedQuestions = {};
  List<Collection> _availableCollections = [];
  Set<int> _currentQuestionCollectionIds = {};

  int _currentIndex = 0;
  bool _manualExplanationRequested = false;
  String _currentPartitionId = 'all';
  int _sessionId = -1;
  String? _imageBasePath;
  bool _isLoading = true;
  bool _isSubmitting = false;
  String? _loadError;

  bool get isPreview => widget.mode == 'Preview';

  @override
  void initState() {
    super.initState();
    final database = context.read<AppDatabase>();
    final paths = context.read<AppPaths>();
    _bookRepo = BookRepository(database);
    _nodeRepo = NodeRepository(database);
    _questionRepo = QuestionRepository(database);
    _collectionRepo = CollectionRepository(database);
    _sessionRepo = StudySessionRepository(database);
    _srsRepo = SrsRepository(database);
    _answerRepo = UserAnswerRepository(database);
    _chatRepo = ChatRepository(database);
    _packageService = PackageService(
      paths: paths,
      database: database,
      fileDialog: context.read<FileDialogPort>(),
    );
    _confettiController = ConfettiController(
      duration: const Duration(seconds: 2),
    );
    _pageController = PageController();
    _feedbackService = widget.feedbackService ?? FeedbackService();
    _aiService = AiService(context.read<SettingsRepository>());
    if (context.read<AppCapabilities>().desktopWindow) {
      HardwareKeyboard.instance.addHandler(_handleDesktopShortcut);
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final settings = context.read<SettingsRepository>();
      _feedbackService.soundEnabled = settings.soundEffects;
      _feedbackService.hapticEnabled = settings.hapticFeedback;
      _feedbackService.continuousFeedback = settings.continuousFeedback;
    });

    _loadData();
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleDesktopShortcut);
    _autoAdvanceTimer?.cancel();
    _confettiController.dispose();
    _pageController.dispose();
    _feedbackService.dispose();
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

      _imageBasePath = await _packageService.getPackageImagePath(
        book.contentHash,
      );
      final nodes = await _nodeRepo.getNodes(widget.bookId);

      List<Question> questions = [];
      if (widget.collectionId != null && widget.collectionId! > 0) {
        questions = await _collectionRepo.getQuestionsByCollection(
          widget.collectionId!,
        );
      } else if (widget.nodeId != null &&
          widget.nodeId!.isNotEmpty &&
          widget.nodeId != 'all') {
        _currentPartitionId = widget.nodeId!;
        questions = await _questionRepo.getQuestionsByNode(widget.nodeId!);
      } else {
        questions = await _questionRepo.getQuestions(widget.bookId);
      }

      // Filter out passage parents that don't have answerable content directly
      final answerableQuestions = questions
          .where((q) => q.isAnswerable || q.choices.isNotEmpty)
          .toList();

      final answers = await _answerRepo.getUserAnswers(widget.bookId);
      final marked = answers.values
          .where((a) => a.isMarked)
          .map((a) => a.questionId)
          .toSet();

      // Check or create study session
      int startIndex = 0;
      if (!isPreview) {
        final sessions = await _sessionRepo.getActiveSessionsPerMode([
          widget.bookId,
        ]);
        final existing = sessions[widget.bookId]?[widget.mode];

        if (existing != null &&
            existing.totalQuestions == answerableQuestions.length) {
          _sessionId = existing.id;
          startIndex = existing.currentIndex.clamp(
            0,
            (answerableQuestions.length - 1).clamp(0, 999999),
          );
        } else {
          _sessionId = await _sessionRepo.saveSession(
            StudySession(
              bookId: widget.bookId,
              mode: widget.mode,
              startTime: DateTime.now().millisecondsSinceEpoch,
              lastActiveTime: DateTime.now().millisecondsSinceEpoch,
              currentIndex: 0,
              totalQuestions: answerableQuestions.length,
            ),
          );
        }
      }

      _currentIndex = startIndex;
      _pageController = PageController(initialPage: startIndex);

      if (!mounted) return;
      setState(() {
        _book = book;
        _nodes = nodes;
        _questions = answerableQuestions;
        _userAnswers = answers;
        _markedQuestions = marked;
        _isLoading = false;
      });

      _loadCollectionData();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _loadError = '$error';
      });
    }
  }

  Future<void> _loadCollectionData() async {
    if (_questions.isEmpty || _currentIndex >= _questions.length) return;
    final currentQ = _questions[_currentIndex];

    final collections = await _collectionRepo.getCollectionsByBook(
      widget.bookId,
    );
    final inIds = await _collectionRepo.getQuestionCollectionIds(currentQ.id);

    if (mounted) {
      setState(() {
        _availableCollections = collections;
        _currentQuestionCollectionIds = inIds;
      });
    }
  }

  Future<void> _saveSessionProgress(int index) async {
    if (_sessionId <= 0 || isPreview) return;
    await _sessionRepo.updateSessionProgress(
      _sessionId,
      index,
      _questions.length,
    );
  }

  void _goToQuestion(int index) {
    if (index < 0 || index >= _questions.length) return;
    _autoAdvanceTimer?.cancel();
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
        isMarked: _markedQuestions.contains(q.id),
        answeredAt: DateTime.now().millisecondsSinceEpoch,
      );

      // Save locally
      setState(() {
        _userAnswers[q.id] = answer;
      });

      // Save database
      await _answerRepo.saveUserAnswer(widget.bookId, q.id, answer);

      if (isCorrect == null) return;

      if (!isPreview) {
        await _srsRepo.applyRating(
          widget.bookId,
          q.id,
          isCorrect ? SrsRating.good : SrsRating.again,
        );
      }

      // Audio & Haptic
      if (isCorrect) {
        _feedbackService.incrementStreak();
        await _feedbackService.playCorrect();

        if (!mounted) return;
        final settings = context.read<SettingsRepository>();
        if (settings.confettiEffect) {
          _confettiController.play();
        }

        if (settings.autoAdvance && _currentIndex < _questions.length - 1) {
          _autoAdvanceTimer?.cancel();
          _autoAdvanceTimer = Timer(const Duration(milliseconds: 900), () {
            if (mounted && _currentIndex < _questions.length - 1) {
              _goToQuestion(_currentIndex + 1);
            }
          });
        }
      } else {
        _feedbackService.resetStreak();
        await _feedbackService.playWrong();
      }
      if (mounted) setState(() => _isSubmitting = false);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _toggleMark() async {
    if (_currentIndex >= _questions.length) return;
    final q = _questions[_currentIndex];
    final isMarked = !_markedQuestions.contains(q.id);

    setState(() {
      if (isMarked) {
        _markedQuestions.add(q.id);
      } else {
        _markedQuestions.remove(q.id);
      }
    });

    await _answerRepo.setMarked(widget.bookId, q.id, isMarked);
  }

  Future<void> _resetCurrentQuestion() async {
    if (_currentIndex >= _questions.length) return;
    final q = _questions[_currentIndex];
    setState(() {
      _userAnswers.remove(q.id);
    });
    await _answerRepo.clearAnswer(q.id);
  }

  Future<void> _resetAllQuestions() async {
    final confirmed = await ConfirmationDialog.show(
      context: context,
      title: context.l10n.resetAllQuestionsTitle,
      message: context.l10n.resetAllQuestionsMessage,
      confirmText: context.l10n.reset,
      isDestructive: true,
    );

    if (confirmed) {
      setState(() {
        _userAnswers.clear();
        _markedQuestions.clear();
        _currentIndex = 0;
      });
      await _answerRepo.clearBookProgress(widget.bookId);
      _goToQuestion(0);
    }
  }

  QuestionStatus _getQuestionStatus(int index) {
    if (index < 0 || index >= _questions.length) {
      return QuestionStatus.unanswered;
    }
    final q = _questions[index];
    if (_markedQuestions.contains(q.id)) return QuestionStatus.marked;
    final answer = _userAnswers[q.id];
    if (answer == null) return QuestionStatus.unanswered;
    return answer.isCorrect == true
        ? QuestionStatus.correct
        : QuestionStatus.wrong;
  }

  void _openAiChat() {
    if (_questions.isEmpty || _currentIndex >= _questions.length) return;
    final q = _questions[_currentIndex];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AiChatDrawer(
        question: q,
        chatRepository: _chatRepo,
        aiService: _aiService,
      ),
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
        currentPartitionId: _currentPartitionId,
        onNodeSelected: (nodeId) async {
          _currentPartitionId = nodeId;
          final List<Question> filtered;
          if (nodeId == 'all') {
            filtered = await _questionRepo.getQuestions(widget.bookId);
          } else {
            filtered = await _questionRepo.getQuestionsByNode(nodeId);
          }
          final ans = filtered
              .where((q) => q.isAnswerable || q.choices.isNotEmpty)
              .toList();
          setState(() {
            _questions = ans;
            _currentIndex = 0;
          });
          _pageController.jumpToPage(0);
        },
      ),
    );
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

  void _openCollectionPicker() {
    if (_questions.isEmpty || _currentIndex >= _questions.length) return;
    final q = _questions[_currentIndex];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          return CollectionPickerSheet(
            collections: _availableCollections,
            questionCollectionIds: _currentQuestionCollectionIds,
            onToggleCollection: (colId) async {
              final isIn = _currentQuestionCollectionIds.contains(colId);
              await _collectionRepo.toggleQuestionInCollection(
                colId,
                q.id,
                isIn,
              );
              final updated = await _collectionRepo.getQuestionCollectionIds(
                q.id,
              );
              setState(() => _currentQuestionCollectionIds = updated);
              setSheetState(() {});
            },
            onCreateCollection: (name) async {
              final now = DateTime.now().millisecondsSinceEpoch;
              await _collectionRepo.insertCollection(
                Collection(bookId: widget.bookId, name: name, createdAt: now),
              );
              final collections = await _collectionRepo.getCollectionsByBook(
                widget.bookId,
              );
              setState(() => _availableCollections = collections);
              setSheetState(() {});
            },
            onDeleteCollection: (colId) async {
              await _collectionRepo.deleteCollection(colId);
              final collections = await _collectionRepo.getCollectionsByBook(
                widget.bookId,
              );
              setState(() => _availableCollections = collections);
              setSheetState(() {});
            },
          );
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
    final currentQ = _questions[_currentIndex];
    final isMarked = _markedQuestions.contains(currentQ.id);

    return Scaffold(
      appBar: AppBar(
        title: Text('${_currentIndex + 1} / $total'),
        actions: [
          IconButton(
            key: AppKeys.practiceBookmarkButton,
            icon: Icon(
              isMarked ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
              color: isMarked ? AppColors.warningColor : null,
            ),
            tooltip: context.l10n.bookmark,
            onPressed: _toggleMark,
          ),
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
          PopupMenuButton<String>(
            key: AppKeys.practiceMoreMenu,
            onSelected: (val) {
              if (val == 'reset_one') _resetCurrentQuestion();
              if (val == 'reset_all') _resetAllQuestions();
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'reset_one',
                child: Text(context.l10n.resetThisQuestion),
              ),
              PopupMenuItem(
                value: 'reset_all',
                child: Text(context.l10n.resetAllQuestions),
              ),
            ],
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
                    setState(() {
                      _currentIndex = index;
                      _manualExplanationRequested = false;
                    });
                    _saveSessionProgress(index);
                    _loadCollectionData();
                  },
                  itemBuilder: (context, index) {
                    final q = _questions[index];
                    final userAnswer = _userAnswers[q.id];
                    final hasAnswered = userAnswer != null;
                    final showAnswer = isPreview || hasAnswered;
                    final stem = q.questionType == QuestionType.cloze
                        ? ClozeTemplate.parse(q.content).stemMarkdown
                        : q.content;

                    return SingleChildScrollView(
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
                                data: q.parentContent!,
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
          // Confetti overlay
          Align(
            alignment: Alignment.topCenter,
            child: ConfettiWidget(
              confettiController: _confettiController,
              blastDirectionality: BlastDirectionality.explosive,
              shouldLoop: false,
              numberOfParticles: 25,
              gravity: 0.3,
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

    return Column(
      children: q.choices.map((choice) {
        final isSelected = userAnswer?.responses.contains(choice.key) ?? false;
        final isCorrectChoice = q.isCorrectChoiceKey(choice.key);

        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: QuizChoiceCard(
            key: AppKeys.quizChoiceCard(choice.key),
            choice: choice,
            isSelected: isSelected,
            showAnswer: showAnswer,
            isCorrectChoice: isCorrectChoice,
            imageBasePath: _imageBasePath,
            onTap: isPreview
                ? null
                : () {
                    _submit([choice.key], q.isCorrectChoiceKey(choice.key));
                  },
          ),
        );
      }).toList(),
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
              key: AppKeys.practiceCollectionsButton,
              icon: const Icon(Icons.bookmark_add_rounded),
              tooltip: context.l10n.collections,
              onPressed: _openCollectionPicker,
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
