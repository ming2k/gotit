import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:ezp/ezp.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/config/app_environment.dart';
import '../../../core/constants/app_keys.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_icons.dart';
import '../../../data/database/app_database.dart';
import '../../../data/models/haptic_mode.dart';
import '../../../data/models/practice_scope.dart';
import '../../../data/models/question.dart';
import '../../../data/repositories/chat_repository.dart';
import '../../../data/repositories/settings_repository.dart';
import '../../../data/repositories/study_session_repository.dart';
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
import 'components/practice_action_bar.dart';
import 'components/practice_question_layout.dart';
import 'components/question_stem.dart';
import 'practice_feedback_controller.dart';
import 'practice_session_controller.dart';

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
  late final PracticeSessionController _session;
  late final PracticeFeedbackController _feedback;
  late final AppLifecycleListener _lifecycle;
  late final PracticeTutor _realTutor;
  PracticeTutor? _alternateTutor;
  final _chats = <(int, bool), AiChatController>{};
  PageController _pageController = PageController();
  int _round = 0;
  late PracticeScope _scope = widget.scope;
  final _explanationAnchor = GlobalKey();
  bool _manualExplanationRequested = false;
  bool _isLoading = true;
  bool _loadFailed = false;

  int get _currentIndex => _session.index;
  List<Question> get _questions => _session.questions;
  bool get isPreview => _session.isPreview;

  @override
  void initState() {
    super.initState();
    final database = context.read<AppDatabase>();
    final paths = context.read<AppPaths>();
    final settings = context.read<SettingsRepository>();
    _realTutor = (
      service: AiService(settings),
      repository: ChatRepository(database),
    );
    _session = PracticeSessionController(
      bookId: widget.bookId,
      mode: widget.mode,
      database: database,
      packages: PackageService(
        paths: paths,
        database: database,
        fileDialog: context.read<FileDialogPort>(),
      ),
    )..addListener(_refresh);
    _feedback = PracticeFeedbackController(
      widget.feedbackService ?? FeedbackService(),
    );
    _lifecycle = AppLifecycleListener(onInactive: _feedback.leavePage);
    _feedback.service
      ..soundEnabled = settings.soundEffects
      ..hapticMode = context.read<AppCapabilities>().haptics
          ? settings.hapticMode
          : HapticMode.off
      ..continuousFeedback = settings.continuousFeedback;

    _loadData();
  }

  @override
  void dispose() {
    _pageController.dispose();
    _lifecycle.dispose();
    _session.dispose();
    _feedback.dispose();
    for (final chat in _chats.values) {
      chat.dispose();
    }
    _realTutor.service.dispose();
    _alternateTutor?.service.dispose();
    super.dispose();
  }

  // Map positions, since imported choices can have arbitrary keys.
  static final _choiceKeys = {
    LogicalKeyboardKey.keyH: 0,
    LogicalKeyboardKey.keyJ: 1,
    LogicalKeyboardKey.keyK: 2,
    LogicalKeyboardKey.keyL: 3,
    LogicalKeyboardKey.keyA: 0,
    LogicalKeyboardKey.keyS: 1,
    LogicalKeyboardKey.keyD: 2,
    LogicalKeyboardKey.keyF: 3,
    LogicalKeyboardKey.digit1: 0,
    LogicalKeyboardKey.digit2: 1,
    LogicalKeyboardKey.digit3: 2,
    LogicalKeyboardKey.digit4: 3,
    LogicalKeyboardKey.digit5: 4,
    LogicalKeyboardKey.digit6: 5,
    LogicalKeyboardKey.digit7: 6,
    LogicalKeyboardKey.digit8: 7,
    LogicalKeyboardKey.digit9: 8,
  };

  KeyEventResult _handleShortcut(FocusNode node, KeyEvent event) {
    final keyboard = HardwareKeyboard.instance;
    if (event is! KeyDownEvent ||
        keyboard.isControlPressed ||
        keyboard.isAltPressed ||
        keyboard.isMetaPressed ||
        keyboard.isShiftPressed ||
        ModalRoute.isCurrentOf(context) != true ||
        !_pageController.hasClients ||
        _pageController.position.isScrollingNotifier.value) {
      return KeyEventResult.ignored;
    }

    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      Navigator.of(context).maybePop();
      return KeyEventResult.handled;
    }

    final q = _session.current;
    if (!node.hasPrimaryFocus &&
        (q.questionType == QuestionType.fillBlank ||
            q.questionType == QuestionType.cloze)) {
      return KeyEventResult.ignored;
    }
    switch (key) {
      case LogicalKeyboardKey.keyQ:
      case LogicalKeyboardKey.arrowLeft:
        _goToQuestion(_currentIndex - 1);
        return KeyEventResult.handled;
      case LogicalKeyboardKey.keyE:
      case LogicalKeyboardKey.arrowRight:
        _goToQuestion(_currentIndex + 1);
        return KeyEventResult.handled;
      case LogicalKeyboardKey.keyW:
        _toggleStar();
        return KeyEventResult.handled;
      case LogicalKeyboardKey.keyR:
        if (!isPreview && !_session.busy(q)) _resetCurrentQuestion();
        return KeyEventResult.handled;
      case LogicalKeyboardKey.keyZ:
        if (_canExplain(q)) _showExplanation();
        return KeyEventResult.handled;
      case LogicalKeyboardKey.keyT:
        _openAiChat(fromKeyboard: true);
        return KeyEventResult.handled;
    }

    final answered = isPreview || _session.answer(q) != null;
    if (key == LogicalKeyboardKey.space || key == LogicalKeyboardKey.enter) {
      // Let Tab-focused controls keep their normal activation keys.
      if (!node.hasPrimaryFocus) return KeyEventResult.ignored;
      if (_session.busy(q)) return KeyEventResult.handled;
      if (answered) {
        if (_currentIndex < _questions.length - 1) {
          _goToQuestion(_currentIndex + 1);
        } else if (!_session.isSaving) {
          _openOverview();
        }
      } else if (q.questionType == QuestionType.flashcard) {
        _submit(q, const []);
      } else if (q.isMultiSelect && _session.responses(q).isNotEmpty) {
        _submit(q, _session.responses(q));
      }
      return KeyEventResult.handled;
    }

    final index = _choiceKeys[key];
    if (answered ||
        _session.busy(q) ||
        index == null ||
        index >= q.choices.length) {
      return KeyEventResult.ignored;
    }
    final choice = q.choices[index].key;
    if (q.isMultiSelect) {
      final selected = _session.responses(q).toSet();
      if (!selected.remove(choice)) selected.add(choice);
      _feedback.service.selection();
      _session.edit(q, [
        for (final option in q.choices)
          if (selected.contains(option.key)) option.key,
      ]);
    } else {
      _submit(q, [choice]);
    }
    return KeyEventResult.handled;
  }

  void _refresh() => setState(() {});

  // A new controller alone inherits the mounted PageView's scroll position.
  // Give each paper its own viewport, even when every question is retried.
  void _startRound() {
    _pageController.dispose();
    _pageController = PageController(
      initialPage: _currentIndex,
      keepPage: false,
    );
    _round++;
    _manualExplanationRequested = false;
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _loadFailed = false;
    });
    try {
      await _session.load(_scope);
      if (!mounted) return;
      if (_session.book == null) {
        Navigator.of(context).pop();
        return;
      }
      setState(() {
        _startRound();
        _isLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadFailed = true);
    }
  }

  void _goToQuestion(int index) {
    if (index < 0 || index >= _questions.length) return;
    _feedback.leavePage();
    if (MediaQuery.disableAnimationsOf(context)) {
      _pageController.jumpToPage(index);
      return;
    }
    _pageController.animateToPage(
      index,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _update(Future<void> operation) async {
    try {
      await operation;
    } catch (_) {
      if (mounted) _showWriteFailure(context.l10n.practiceUpdateFailed);
    }
  }

  void _showWriteFailure(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _changePage(int index) {
    _feedback.leavePage();
    _manualExplanationRequested = false;
    unawaited(_update(_session.changePage(index)));
  }

  Future<void> _submit(Question q, List<String> responses) async {
    final interactions = _feedback.interactions;
    final ({bool? correct, bool recovered})? result;
    try {
      result = await _session.submit(q, responses);
    } catch (_) {
      if (mounted) _showWriteFailure(context.l10n.answerSaveFailed);
      return;
    }
    if (!mounted || result == null || _isLoading || _session.current != q) {
      return;
    }
    unawaited(_update(_session.savePosition()));
    final correct = result.correct;
    if (correct == null || interactions != _feedback.interactions) return;

    final settings = context.read<SettingsRepository>();
    final autoNext =
        !q.isMultiSelect &&
        !(settings.showAnalysis && q.explanation.trim().isNotEmpty) &&
        !MediaQuery.accessibleNavigationOf(context) &&
        _currentIndex < _questions.length - 1;
    _feedback.grade(
      correct: correct,
      recovered: result.recovered,
      settings: settings,
      reduceMotion: MediaQuery.disableAnimationsOf(context),
      advance: !autoNext
          ? null
          : () {
              if (mounted &&
                  ModalRoute.isCurrentOf(context) == true &&
                  _session.current == q) {
                _goToQuestion(_currentIndex + 1);
              }
            },
    );
  }

  void _toggleStar() {
    _feedback.pause();
    _feedback.service.selection();
    unawaited(_update(_session.toggleStar()));
  }

  void _resetCurrentQuestion() {
    _feedback.leavePage();
    _manualExplanationRequested = false;
    unawaited(_update(_session.reset()));
  }

  void _openAiChat({bool fromKeyboard = false}) {
    _feedback.pause();
    final q = _session.current;
    final factory = context.read<AppEnvironment?>()?.practiceTutorFactory;
    final settings = context.read<SettingsRepository>();
    final keyboard =
        fromKeyboard || context.read<AppCapabilities>().desktopWindow;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ListenableBuilder(
        listenable: settings,
        builder: (_, _) {
          // A key can be added or removed from the sheet's settings route.
          // Never reuse a controller or its drafts across storage backends.
          final alternate = factory != null && factory.enabled(settings);
          final tutor = alternate
              ? (_alternateTutor ??= factory.create(settings))
              : _realTutor;
          final chat = _chats.putIfAbsent((
            q.id,
            alternate,
          ), () => AiChatController(q, tutor.repository, tutor.service));
          return AiChatDrawer(
            key: ObjectKey(chat),
            controller: chat,
            answer: isPreview ? null : _session.answer(q),
            preview: isPreview,
            autofocusComposer: keyboard,
          );
        },
      ),
    );
  }

  void _openNodePicker() {
    _feedback.pause();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => NodePickerSheet(
        nodes: _session.nodes,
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
    if (scope == _scope || _session.isSaving) return;
    _feedback.leavePage();
    _scope = scope;
    _loadData();
  }

  Future<void> _openOverview() async {
    _feedback.pause();
    final items = [
      for (final (index, q) in _questions.indexed)
        (status: _session.status(index), starred: _session.starred(q)),
    ];
    final round = _session.roundComplete ? _session.roundProgress : null;
    final action = await showModalBottomSheet<OverviewAction>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => OverviewSheet(
        items: items,
        currentIndex: _currentIndex,
        completedRound: round,
        onSelectQuestion: _goToQuestion,
      ),
    );
    if (!mounted || action == null) return;
    switch (action) {
      case OverviewAction.finish:
        await Navigator.of(context).maybePop();
      case OverviewAction.retry:
        _feedback.leavePage();
        final scope = _session.retryMistakes();
        if (scope == null) return;
        setState(() {
          _scope = scope;
          _startRound();
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsRepository>();

    if (_loadFailed) {
      return Scaffold(
        appBar: AppBar(
          title: Text(_session.book?.displayName ?? context.l10n.quiz),
        ),
        body: ErrorState(onRetry: _loadData),
      );
    }

    if (_isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (_questions.isEmpty) {
      return Scaffold(
        appBar: AppBar(
          title: Text(_session.book?.displayName ?? context.l10n.quiz),
        ),
        body: EmptyState(
          icon: AppIcons.questions,
          title: context.l10n.noQuestionsSection,
          message: context.l10n.noQuestionsMessage,
        ),
      );
    }

    return FocusScope(
      autofocus: true,
      skipTraversal: true,
      onKeyEvent: _handleShortcut,
      child: _buildPractice(settings),
    );
  }

  Widget _buildPractice(SettingsRepository settings) {
    final total = _questions.length;
    final progress = (_currentIndex + 1) / total;
    final current = _session.current;
    final starred = _session.starred(current);
    final isLast = _currentIndex == total - 1;
    final needsCheck =
        current.isMultiSelect && !isPreview && _session.answer(current) == null;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 8,
        title: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            '${_currentIndex + 1} / $total',
            semanticsLabel: context.l10n.questionOf(_currentIndex + 1, total),
          ),
        ),
        actions: [
          IconButton(
            key: AppKeys.practiceStarButton,
            icon: Icon(
              starred ? AppIcons.starred : AppIcons.star,
              color: starred ? AppColors.warningColor : null,
            ),
            tooltip: starred ? context.l10n.unstar : context.l10n.star,
            onPressed: _toggleStar,
          ),
          if (_scope.isResumable)
            IconButton(
              key: AppKeys.practiceChaptersButton,
              icon: const Icon(AppIcons.chapters),
              tooltip: context.l10n.chapters,
              onPressed: _session.isSaving ? null : _openNodePicker,
            ),
          IconButton(
            key: AppKeys.practiceOverviewButton,
            icon: const Icon(AppIcons.overview),
            tooltip: context.l10n.overview,
            onPressed: _session.isSaving ? null : _openOverview,
          ),
          if (!isPreview)
            IconButton(
              key: AppKeys.practiceResetButton,
              icon: const Icon(AppIcons.reset),
              tooltip: context.l10n.resetThisQuestion,
              onPressed: _session.busy(current) ? null : _resetCurrentQuestion,
            ),
        ],
      ),
      body: Listener(
        onPointerDown: (_) => _feedback.pause(),
        child: Column(
          children: [
            if (settings.showPracticeProgress)
              DopamineProgressBar(progress: progress),
            Expanded(
              child: PageView.builder(
                key: AppKeys.practiceRound(_round),
                controller: _pageController,
                itemCount: _questions.length,
                onPageChanged: _changePage,
                itemBuilder: (context, index) =>
                    _buildPage(_questions[index], settings),
              ),
            ),
            PracticeActionBar(
              confetti:
                  settings.confettiEffect &&
                      !MediaQuery.disableAnimationsOf(context)
                  ? _feedback.confetti
                  : null,
              burst: _feedback.burst,
              needsCheck: needsCheck,
              isLast: isLast,
              hasSummary: isLast && _session.roundComplete,
              onPrevious: _currentIndex == 0
                  ? null
                  : () => _goToQuestion(_currentIndex - 1),
              onNext: isLast
                  ? (_session.isSaving ? null : _openOverview)
                  : () => _goToQuestion(_currentIndex + 1),
              onCheck:
                  needsCheck &&
                      !_session.busy(current) &&
                      _session.responses(current).isNotEmpty
                  ? () => _submit(current, _session.responses(current))
                  : null,
              onExplanation: _canExplain(current) ? _showExplanation : null,
              onTutor: _openAiChat,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPage(Question q, SettingsRepository settings) {
    final showAnswer = isPreview || _session.answer(q) != null;
    final flashcard = q.questionType == QuestionType.flashcard;
    return PracticeQuestionLayout(
      key: AppKeys.practicePage('${q.id}_${_session.resetCount(q)}'),
      hasChoices: q.choices.isNotEmpty,
      onUserScroll: _feedback.pause,
      reading: flashcard
          ? null
          : QuestionStem(question: q, imageBasePath: _session.imageBasePath),
      questionBody: _buildQuestionBody(q, showAnswer),
      explanation:
          _canExplain(q) &&
              (settings.showAnalysis ||
                  (_manualExplanationRequested && q == _session.current))
          ? _buildExplanationSection(q)
          : null,
    );
  }

  Widget _buildQuestionBody(Question q, bool showAnswer) {
    final ValueChanged<List<String>>? submit = isPreview || _session.busy(q)
        ? null
        : (responses) => _submit(q, responses);
    if (q.questionType == QuestionType.flashcard) {
      return FlashcardView(
        question: q,
        revealed: showAnswer,
        imageBasePath: _session.imageBasePath,
        onReveal: submit == null ? null : () => submit(const []),
      );
    }
    if (q.choices.isEmpty) {
      return ClozeInputView(
        question: q,
        responses: _session.responses(q),
        showAnswer: showAnswer,
        onDraftChanged: submit == null
            ? null
            : (draft) => _session.edit(q, draft),
        onSubmit: submit,
      );
    }
    return ChoiceQuestionView(
      question: q,
      responses: _session.responses(q),
      showAnswer: showAnswer,
      showSubmitButton: false,
      imageBasePath: _session.imageBasePath,
      onDraftChanged: (keys) => _session.edit(q, keys),
      onSelectionChanged: _feedback.service.selection,
      onSubmit: submit,
    );
  }

  bool _canExplain(Question q) =>
      (isPreview || _session.answer(q) != null) &&
      q.questionType != QuestionType.flashcard &&
      q.explanation.trim().isNotEmpty;

  void _showExplanation() {
    _feedback.pause();
    final question = _session.current;
    setState(() => _manualExplanationRequested = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _explanationAnchor.currentContext;
      if (!mounted ||
          target == null ||
          _isLoading ||
          _session.current != question) {
        return;
      }
      // Scroll only the vertical question body, never the surrounding PageView.
      Scrollable.of(target, axis: Axis.vertical).position.ensureVisible(
        target.findRenderObject()!,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    });
  }

  Widget _buildExplanationSection(Question q) {
    final theme = Theme.of(context);
    return Padding(
      key: q == _session.current ? _explanationAnchor : null,
      padding: const EdgeInsets.only(top: 16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(16),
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
            const SizedBox(height: 6),
            MarkdownView(
              data: q.explanation,
              imageBasePath: _session.imageBasePath,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
