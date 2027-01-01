import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:ezp/ezp.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_keys.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_icons.dart';
import '../../../data/database/app_database.dart';
import '../../../data/models/haptic_mode.dart';
import '../../../data/models/practice_round.dart';
import '../../../data/models/practice_scope.dart';
import '../../../data/models/question.dart';
import '../../../data/repositories/settings_repository.dart';
import '../../../data/repositories/study_session_repository.dart';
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
import '../../common/round_labels.dart';
import 'components/answer_history.dart';
import 'components/choice_question_view.dart';
import 'components/cloze_input_view.dart';
import 'components/flashcard_view.dart';
import 'components/node_picker_sheet.dart';
import 'components/overview_sheet.dart';
import 'components/practice_action_bar.dart';
import 'components/practice_question_layout.dart';
import 'components/practice_search_sheet.dart';
import 'components/question_stem.dart';
import 'components/tutor_sheet.dart';
import 'practice_feedback_controller.dart';
import 'practice_session_controller.dart';

class PracticeScreen extends StatefulWidget {
  final int bookId;
  final PracticeScope scope;
  final String mode; // 'Practice' or 'Preview'
  final int? roundId;
  final bool fresh;
  final int? parentRoundId;
  final SelectedOrigin? selectedOrigin;
  final List<int>? questionIds;
  final FeedbackService? feedbackService;

  const PracticeScreen({
    super.key,
    required this.bookId,
    this.scope = const BookScope(),
    this.mode = StudySessionRepository.modePractice,
    this.roundId,
    this.fresh = false,
    this.parentRoundId,
    this.selectedOrigin,
    this.questionIds,
    this.feedbackService,
  });

  /// Pushes practice full-screen above the tab shell and completes when the
  /// learner leaves it, so callers can refresh.
  static Future<void> open(
    BuildContext context, {
    required int bookId,
    PracticeScope scope = const BookScope(),
    String mode = StudySessionRepository.modePractice,
    int? roundId,
    bool fresh = false,
    int? parentRoundId,
    SelectedOrigin? selectedOrigin,
    List<int>? questionIds,
  }) {
    return Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        builder: (_) => PracticeScreen(
          bookId: bookId,
          scope: scope,
          mode: mode,
          roundId: roundId,
          fresh: fresh,
          parentRoundId: parentRoundId,
          selectedOrigin: selectedOrigin,
          questionIds: questionIds,
        ),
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
      ..add(StringProperty('mode', mode))
      ..add(IntProperty('roundId', roundId))
      ..add(IntProperty('parentRoundId', parentRoundId))
      ..add(EnumProperty<SelectedOrigin>('selectedOrigin', selectedOrigin))
      ..add(IntProperty('questionCount', questionIds?.length))
      ..add(FlagProperty('fresh', value: fresh, ifTrue: 'new round'));
  }
}

class _PracticeScreenState extends State<PracticeScreen> {
  late final PracticeSessionController _session;
  late final PracticeFeedbackController _feedback;
  late final AppLifecycleListener _lifecycle;
  late final TutorSheetHost _tutor;
  PageController _pageController = PageController();
  int? _targetIndex;
  int _navigationEpoch = 0;
  int _round = 0;
  late PracticeScope _scope = widget.scope;
  final _activePageContent = GlobalKey();
  final _explanationAnchor = GlobalKey();
  bool _manualExplanationRequested = false;
  bool _initialLoad = true;
  bool _openingOverview = false;
  bool _isLoading = true;
  bool _loadFailed = false;

  int get _currentIndex => _session.index;
  List<Question> get _questions => _session.questions;
  bool get isPreview => _session.isPreview;
  bool get _canSwitchChapter =>
      _scope.supportsChapterPicker && !(isPreview && _session.round != null);

  @override
  void initState() {
    super.initState();
    final database = context.read<AppDatabase>();
    final paths = context.read<AppPaths>();
    final settings = context.read<SettingsRepository>();
    _tutor = TutorSheetHost(database: database, settings: settings);
    _session = PracticeSessionController(
      bookId: widget.bookId,
      mode: widget.mode,
      onDraftFailure: () => _showWriteFailure(context.l10n.practiceDraftFailed),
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
    _tutor.dispose();
    super.dispose();
  }

  // Map positions, since imported choices can have arbitrary keys.
  static final _choiceKeys = {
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

  bool _isResetShortcut(LogicalKeyboardKey key, HardwareKeyboard keyboard) {
    return _isPrimaryChord(key, LogicalKeyboardKey.keyR, keyboard);
  }

  bool _isSearchShortcut(LogicalKeyboardKey key, HardwareKeyboard keyboard) {
    return _isPrimaryChord(key, LogicalKeyboardKey.keyF, keyboard);
  }

  bool _isPrimaryChord(
    LogicalKeyboardKey actual,
    LogicalKeyboardKey expected,
    HardwareKeyboard keyboard,
  ) {
    if (actual != expected ||
        keyboard.isAltPressed ||
        keyboard.isShiftPressed) {
      return false;
    }
    final ctrl = keyboard.isControlPressed;
    final meta = keyboard.isMetaPressed;
    final platform = Theme.of(context).platform;
    final isApple =
        platform == TargetPlatform.iOS || platform == TargetPlatform.macOS;
    return (ctrl && !meta) || (isApple && meta && !ctrl);
  }

  KeyEventResult _handleShortcut(FocusNode node, KeyEvent event) {
    final keyboard = HardwareKeyboard.instance;
    final isDown = event is KeyDownEvent;
    final isRepeat = event is KeyRepeatEvent;
    if ((!isDown && !isRepeat) ||
        ModalRoute.isCurrentOf(context) != true ||
        !_pageController.hasClients) {
      return KeyEventResult.ignored;
    }

    final key = event.logicalKey;
    final hasModifiers =
        keyboard.isControlPressed ||
        keyboard.isAltPressed ||
        keyboard.isMetaPressed ||
        keyboard.isShiftPressed;
    final isReset = _isResetShortcut(key, keyboard);
    final isSearch = _isSearchShortcut(key, keyboard);
    if (hasModifiers && !isReset && !isSearch) {
      return KeyEventResult.ignored;
    }

    if (key == LogicalKeyboardKey.escape) {
      final editable = FocusManager.instance.primaryFocus?.context
          ?.findAncestorStateOfType<EditableTextState>();
      if (editable != null) {
        if (!editable.textEditingValue.composing.isCollapsed) {
          return KeyEventResult.skipRemainingHandlers;
        }
        if (isDown) FocusManager.instance.primaryFocus?.unfocus();
        return KeyEventResult.handled;
      }
      if (!isDown) return KeyEventResult.ignored;
      Navigator.of(context).maybePop();
      return KeyEventResult.handled;
    }

    if (isSearch) {
      if (isDown) _openSearch(autofocus: true);
      return KeyEventResult.handled;
    }

    final q = _session.current;
    if (!node.hasPrimaryFocus &&
        (q.questionType == QuestionType.fillBlank ||
            q.questionType == QuestionType.cloze)) {
      return KeyEventResult.ignored;
    }

    switch (key) {
      case LogicalKeyboardKey.keyW:
      case LogicalKeyboardKey.arrowLeft:
        _stepQuestion(-1);
        return KeyEventResult.handled;
      case LogicalKeyboardKey.keyE:
      case LogicalKeyboardKey.arrowRight:
        _stepQuestion(1);
        return KeyEventResult.handled;
    }

    if (_targetIndex != null ||
        _pageController.position.isScrollingNotifier.value) {
      return KeyEventResult.ignored;
    }

    if (isReset) {
      if (isDown && !isPreview && !_session.busy(q)) {
        _resetCurrentQuestion();
      }
      return KeyEventResult.handled;
    }

    switch (key) {
      case LogicalKeyboardKey.arrowUp:
        _scrollCurrentPage(pixels: -120);
        return KeyEventResult.handled;
      case LogicalKeyboardKey.arrowDown:
        _scrollCurrentPage(pixels: 120);
        return KeyEventResult.handled;
      case LogicalKeyboardKey.pageUp:
        _scrollCurrentPage(viewportFraction: -0.8);
        return KeyEventResult.handled;
      case LogicalKeyboardKey.pageDown:
        _scrollCurrentPage(viewportFraction: 0.8);
        return KeyEventResult.handled;
    }

    if (!isDown) {
      return KeyEventResult.ignored;
    }

    switch (key) {
      case LogicalKeyboardKey.keyQ:
        _toggleStar();
        return KeyEventResult.handled;
      case LogicalKeyboardKey.keyZ:
        if (_canExplain(q)) _showExplanation();
        return KeyEventResult.handled;
      case LogicalKeyboardKey.keyT:
        _openAiChat(fromKeyboard: true);
        return KeyEventResult.handled;
      case LogicalKeyboardKey.slash:
        _openSearch(autofocus: true);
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
    _targetIndex = null;
    _navigationEpoch++;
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
      final pending = _session.pendingRoundId;
      final launch = _initialLoad && pending == null;
      await _session.load(
        _scope,
        roundId: pending ?? (launch ? widget.roundId : null),
        fresh: launch && widget.fresh,
        parentRoundId: launch ? widget.parentRoundId : null,
        selectedOrigin: launch ? widget.selectedOrigin : null,
        questionIds: launch ? widget.questionIds : null,
      );
      if (!mounted) return;
      if (_session.book == null) {
        Navigator.of(context).pop();
        return;
      }
      setState(() {
        _initialLoad = false;
        _scope = _session.round?.scope ?? _scope;
        _startRound();
        _isLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadFailed = true);
    }
  }

  void _stepQuestion(int delta) {
    final base = _targetIndex ?? _currentIndex;
    _goToQuestion(base + delta);
  }

  void _goToQuestion(int index) {
    if (index < 0 || index >= _questions.length) return;
    if (!_pageController.hasClients) return;
    if (_targetIndex == null &&
        index == _currentIndex &&
        !_pageController.position.isScrollingNotifier.value) {
      return;
    }
    _feedback.leavePage();
    if ((index - _currentIndex).abs() > 1 ||
        MediaQuery.disableAnimationsOf(context)) {
      _targetIndex = null;
      _navigationEpoch++;
      _pageController.jumpToPage(index);
      return;
    }
    _targetIndex = index;
    final epoch = ++_navigationEpoch;
    unawaited(
      _pageController
          .animateToPage(
            index,
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
          )
          .whenComplete(() {
            if (_navigationEpoch == epoch) _targetIndex = null;
          }),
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
    final correct = result.correct;
    if (correct == null || interactions != _feedback.interactions) return;

    final settings = context.read<SettingsRepository>();
    final autoNext =
        !q.isMultiSelect &&
        !_showsComparison(q) &&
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

  void _scrollCurrentPage({double? pixels, double? viewportFraction}) {
    final target = _activePageContent.currentContext;
    if (target == null) return;
    final scrollable = Scrollable.maybeOf(target, axis: Axis.vertical);
    if (scrollable == null) return;
    final position = scrollable.position;
    if (!position.hasContentDimensions || position.maxScrollExtent <= 0) {
      return;
    }
    _feedback.pause();
    final delta =
        pixels ?? (position.viewportDimension * (viewportFraction ?? 0));
    final next = (position.pixels + delta).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if (next == position.pixels) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      position.jumpTo(next);
      return;
    }
    unawaited(
      position.animateTo(
        next,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOutCubic,
      ),
    );
  }

  void _openAiChat({bool fromKeyboard = false}) {
    _feedback.pause();
    final q = _session.current;
    _tutor.open(
      context,
      question: q,
      answer: isPreview ? null : _session.answer(q),
      preview: isPreview,
      fromKeyboard: fromKeyboard,
    );
  }

  void _openSearch({bool autofocus = true}) {
    _feedback.pause();
    final queueIndexByQuestionId = <int, int>{
      for (final (index, q) in _questions.indexed) q.id: index,
    };
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => PracticeSearchSheet(
        bookId: widget.bookId,
        nodes: _session.nodes,
        queueIndexByQuestionId: queueIndexByQuestionId,
        queueAnswers: _session.visibleAnswers,
        currentIndex: _currentIndex,
        imageBasePath: _session.imageBasePath,
        isPreview: isPreview,
        autofocus: autofocus,
        onJumpToQuestion: _goToQuestion,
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
    if (_openingOverview) return;
    _openingOverview = true;
    ({int corrected, int regressed, int? before})? changes;
    try {
      if (round != null) changes = await _session.changes();
    } catch (_) {
      // The current paper and retry action remain usable if history fails.
      if (mounted) _showWriteFailure(context.l10n.loadFailed);
    } finally {
      _openingOverview = false;
    }
    if (!mounted || ModalRoute.isCurrentOf(context) != true) return;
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
        changes: changes,
        onSelectQuestion: _goToQuestion,
      ),
    );
    if (!mounted || action == null) return;
    switch (action) {
      case OverviewAction.finish:
        await Navigator.of(context).maybePop();
      case OverviewAction.retry:
        _feedback.leavePage();
        setState(() => _isLoading = true);
        try {
          final scope = await _session.retryMistakes();
          if (!mounted || scope == null) return;
          _scope = scope;
          _startRound();
        } catch (_) {
          if (!mounted) return;
          if (_session.pendingRoundId != null) {
            _loadFailed = true;
          } else {
            _showWriteFailure(context.l10n.practiceUpdateFailed);
          }
        } finally {
          if (mounted) setState(() => _isLoading = false);
        }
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
    final progress = _session.studiedCount / total;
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
            key: AppKeys.practiceSearchButton,
            icon: const Icon(AppIcons.search),
            tooltip: context.l10n.searchTooltip,
            onPressed: _openSearch,
          ),
          IconButton(
            key: AppKeys.practiceStarButton,
            icon: Icon(
              starred ? AppIcons.starred : AppIcons.star,
              color: starred ? AppColors.warningColor : null,
            ),
            tooltip: starred ? context.l10n.unstar : context.l10n.star,
            onPressed: _toggleStar,
          ),
          IconButton(
            key: AppKeys.practiceOverviewButton,
            icon: const Icon(AppIcons.overview),
            tooltip: context.l10n.overview,
            onPressed: _session.isSaving ? null : _openOverview,
          ),
          if (_canSwitchChapter || !isPreview)
            PopupMenuButton<String>(
              key: AppKeys.practiceMoreMenu,
              icon: const Icon(AppIcons.more),
              tooltip: context.l10n.moreOptionsTooltip,
              onSelected: (value) {
                if (value == 'chapters') _openNodePicker();
                if (value == 'reset') _resetCurrentQuestion();
              },
              itemBuilder: (context) => [
                if (_canSwitchChapter)
                  PopupMenuItem<String>(
                    key: AppKeys.practiceChaptersButton,
                    value: 'chapters',
                    enabled: !_session.isSaving,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(AppIcons.chapters, size: AppIconSize.list),
                        const SizedBox(width: 12),
                        Flexible(child: Text(context.l10n.chapters)),
                      ],
                    ),
                  ),
                if (!isPreview)
                  PopupMenuItem<String>(
                    key: AppKeys.practiceResetButton,
                    value: 'reset',
                    enabled: !_session.busy(current),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(AppIcons.reset, size: AppIconSize.list),
                        const SizedBox(width: 12),
                        Flexible(child: Text(context.l10n.resetThisQuestion)),
                      ],
                    ),
                  ),
              ],
            ),
        ],
      ),
      body: Listener(
        onPointerDown: (_) => _feedback.pause(),
        child: Column(
          children: [
            if (MediaQuery.viewInsetsOf(context).bottom == 0)
              _roundHeading(settings.showPracticeProgress),
            if (!isPreview && settings.showPracticeProgress)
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

  Widget _roundHeading(bool showProgress) {
    final strings = context.l10n;
    final theme = Theme.of(context);
    final round = _session.round;
    final title = round == null
        ? strings.practicePreviewNote
        : roundLabel(context, round, chapter: round.chapterTitle);
    final label = isPreview && round != null
        ? '${strings.preview} · $title'
        : title;
    return Padding(
      key: AppKeys.practiceRoundLabel,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Row(
        children: [
          Expanded(
            child: Tooltip(
              message: label,
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelLarge,
              ),
            ),
          ),
          if (showProgress && !isPreview) ...[
            const SizedBox(width: 8),
            Text(
              '${_session.studiedCount}/${_questions.length}',
              semanticsLabel: strings.studiedProgress(
                _session.studiedCount,
                _questions.length,
              ),
              style: theme.textTheme.labelMedium,
            ),
          ],
        ],
      ),
    );
  }

  bool _showsComparison(Question q) =>
      q.questionType != QuestionType.flashcard &&
      _session.answer(q) != null &&
      (isPreview || _session.previous(q) != null || _scope is ReviewScope);

  Widget _buildPage(Question q, SettingsRepository settings) {
    final showAnswer = isPreview || _session.answer(q) != null;
    final flashcard = q.questionType == QuestionType.flashcard;
    return PracticeQuestionLayout(
      key: AppKeys.practicePage('${q.id}_${_session.resetCount(q)}'),
      contentKey: q == _session.current ? _activePageContent : null,
      hasChoices: q.choices.isNotEmpty,
      onUserScroll: _feedback.pause,
      reading: flashcard
          ? null
          : QuestionStem(question: q, imageBasePath: _session.imageBasePath),
      questionBody: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildQuestionBody(q, showAnswer),
          if (isPreview && _session.round == null)
            AnswerHistory(
              key: AppKeys.practiceHistory,
              questionId: q.id,
              load: () => _session.history(q),
            )
          else if (_showsComparison(q))
            AnswerComparison(
              key: AppKeys.practiceComparison,
              answer: _session.answer(q)!,
              expected: q.answerLabel,
              previous: _session.previous(q),
            ),
        ],
      ),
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
      if (isPreview && _session.answer(q) == null) {
        return Text(context.l10n.correctAnswer(q.answerLabel));
      }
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
