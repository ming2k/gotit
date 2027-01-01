import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_keys.dart';
import '../../../core/theme/app_icons.dart';
import '../../../data/database/app_database.dart';
import '../../../data/models/book.dart';
import '../../../data/models/node.dart';
import '../../../data/models/practice_progress.dart';
import '../../../data/models/practice_scope.dart';
import '../../../data/models/question_search.dart';
import '../../../data/models/practice_round.dart';
import '../../../data/models/user_answer.dart';
import '../../../data/repositories/book_repository.dart';
import '../../../data/repositories/practice_round_repository.dart';
import '../../../data/repositories/review_repository.dart';
import '../../../data/repositories/node_repository.dart';
import '../../../data/repositories/question_repository.dart';
import '../../../data/repositories/study_session_repository.dart';
import '../../../data/repositories/user_answer_repository.dart';
import '../../../domain/services/package_service.dart';
import '../../../l10n/l10n.dart';
import '../../../platform/app_paths.dart';
import '../../../platform/file_dialog.dart';
import '../../common/confirmation_dialog.dart';
import '../../common/backup_actions.dart';
import '../../common/empty_state.dart';
import '../../common/error_state.dart';
import '../../common/metric_card.dart';
import '../../common/app_card.dart';
import '../../common/question_search_widgets.dart';
import '../../common/round_tile.dart';
import '../../common/round_labels.dart';
import '../../common/study_controls.dart';
import '../practice/practice_screen.dart';
import 'round_history.dart';

enum _DetailTab { active, chapters, history }

class BookDetailScreen extends StatefulWidget {
  final int bookId;
  final VoidCallback? onUpdated;
  final Listenable? refreshSignal;

  const BookDetailScreen({
    super.key,
    required this.bookId,
    this.onUpdated,
    this.refreshSignal,
  });

  @override
  State<BookDetailScreen> createState() => _BookDetailScreenState();

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties
      ..add(IntProperty('bookId', bookId))
      ..add(
        FlagProperty(
          'hasRefreshSignal',
          value: refreshSignal != null,
          ifTrue: 'refreshable',
        ),
      )
      ..add(ObjectFlagProperty<VoidCallback>.has('onUpdated', onUpdated));
  }
}

class _BookDetailScreenState extends State<BookDetailScreen> {
  late final BookRepository _bookRepo;
  late final NodeRepository _nodeRepo;
  late final QuestionRepository _questionRepo;
  late final PracticeRoundRepository _roundRepo;
  late final UserAnswerRepository _answerRepo;
  late final ReviewRepository _reviewRepo;
  late final PackageService _packageService;

  Book? _book;
  List<Node> _nodes = [];
  List<PracticeRound> _rounds = const [];
  _DetailTab _tab = _DetailTab.active;
  bool _openingHistory = false;
  ReviewCounts _reviewCounts = ReviewCounts.empty;
  Map<String, PracticeRound> _chapters = const {};
  PracticeProgress _progress = PracticeProgress.empty;
  Map<String, PracticeProgress> _nodeProgress = const {};
  Map<int, UserAnswer> _answersByQuestion = const {};
  bool _isLoading = true;
  int _loadGeneration = 0;
  String? _loadError;

  bool _isSearchActive = false;
  bool _isSearching = false;
  String _searchQuery = '';
  Set<QuestionSearchField> _searchFields = QuestionSearchField.defaults;
  List<QuestionSearchHit> _searchHits = const [];
  bool _searchHasMore = false;
  int _searchGeneration = 0;
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    final database = context.read<AppDatabase>();
    final paths = context.read<AppPaths>();
    _bookRepo = BookRepository(database);
    _nodeRepo = NodeRepository(database);
    _questionRepo = QuestionRepository(database);
    _roundRepo = PracticeRoundRepository(database);
    _answerRepo = UserAnswerRepository(database);
    _reviewRepo = ReviewRepository(database);
    _packageService = PackageService(
      paths: paths,
      database: database,
      fileDialog: context.read<FileDialogPort>(),
    );
    widget.refreshSignal?.addListener(_loadData);
    _loadData();
  }

  @override
  void didUpdateWidget(BookDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshSignal != widget.refreshSignal) {
      oldWidget.refreshSignal?.removeListener(_loadData);
      widget.refreshSignal?.addListener(_loadData);
    }
    if (oldWidget.bookId != widget.bookId) _loadData();
  }

  @override
  void dispose() {
    widget.refreshSignal?.removeListener(_loadData);
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    final generation = ++_loadGeneration;
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final book = await _bookRepo.getBookById(widget.bookId);
      if (!mounted || generation != _loadGeneration) return;
      if (book == null) {
        Navigator.of(context).pop();
        return;
      }

      final (
        nodes,
        rounds,
        counts,
        directNodeProgress,
        answers,
        progress,
      ) = await (
        _nodeRepo.getNodes(widget.bookId),
        _roundRepo.list(bookId: widget.bookId),
        _reviewRepo.getCounts(bookIds: [widget.bookId]),
        _answerRepo.getNodeProgressSummaries(widget.bookId),
        _answerRepo.getLatestAnswers(widget.bookId),
        _answerRepo.getProgressSummaries([widget.bookId]),
      ).wait;

      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _book = book;
        _nodes = nodes;
        _rounds = rounds;
        _chapters = {
          for (final r in rounds.reversed)
            if (r.scope.nodeId != null) r.scope.nodeId!: r,
        };
        _reviewCounts = counts[widget.bookId] ?? ReviewCounts.empty;
        _progress = progress[widget.bookId] ?? PracticeProgress.empty;
        _nodeProgress = _aggregateNodeProgress(nodes, directNodeProgress);
        _answersByQuestion = answers;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _isLoading = false;
        _loadError = '$error';
      });
    }
  }

  Map<String, PracticeProgress> _aggregateNodeProgress(
    List<Node> nodes,
    Map<String, PracticeProgress> direct,
  ) {
    final aggregated = <String, PracticeProgress>{};
    PracticeProgress walk(Node node) {
      var total = direct[node.id] ?? PracticeProgress.empty;
      for (final child in node.children) {
        total = total + walk(child);
      }
      if (total.studiedCount > 0) aggregated[node.id] = total;
      return total;
    }

    for (final root in nodes) {
      walk(root);
    }
    return aggregated;
  }

  Future<void> _updateSearch(String query) => _runSearch(query, _searchFields);

  void _toggleSearchField(QuestionSearchField field) {
    final next = toggleQuestionSearchField(_searchFields, field);
    if (next.length == _searchFields.length &&
        next.containsAll(_searchFields)) {
      return;
    }
    _runSearch(_searchQuery, next);
  }

  void _includeExplanationInSearch() {
    if (_searchFields.contains(QuestionSearchField.explanation)) return;
    _runSearch(_searchQuery, {
      ..._searchFields,
      QuestionSearchField.explanation,
    });
  }

  Future<void> _runSearch(String query, Set<QuestionSearchField> fields) async {
    final generation = ++_searchGeneration;
    setState(() {
      _searchQuery = query;
      _searchFields = fields;
      if (query.trim().isEmpty) {
        _isSearching = false;
        _searchHits = const [];
        _searchHasMore = false;
      } else {
        _isSearching = true;
      }
    });
    if (query.trim().isEmpty) return;
    try {
      final result = await _questionRepo.searchInBook(
        widget.bookId,
        query,
        fields: fields,
      );
      if (!mounted || generation != _searchGeneration) return;
      setState(() {
        _searchHits = result.hits;
        _searchHasMore = result.hasMore;
        _isSearching = false;
      });
    } catch (_) {
      if (!mounted || generation != _searchGeneration) return;
      setState(() {
        _searchHits = const [];
        _searchHasMore = false;
        _isSearching = false;
      });
    }
  }

  void _closeSearch() {
    _searchController.clear();
    _searchGeneration++;
    setState(() {
      _isSearchActive = false;
      _isSearching = false;
      _searchQuery = '';
      _searchFields = QuestionSearchField.defaults;
      _searchHits = const [];
      _searchHasMore = false;
    });
  }

  Future<void> _practice({
    PracticeScope scope = const BookScope(),
    String mode = StudySessionRepository.modePractice,
    int? roundId,
    bool fresh = false,
    int? parentRoundId,
    List<int>? questionIds,
    SelectedOrigin? selectedOrigin,
  }) async {
    await PracticeScreen.open(
      context,
      bookId: widget.bookId,
      scope: scope,
      mode: mode,
      roundId: roundId,
      fresh: fresh,
      parentRoundId: parentRoundId,
      questionIds: questionIds,
      selectedOrigin: selectedOrigin,
    );
    if (!mounted) return;
    await _loadData();
    if (mounted) widget.onUpdated?.call();
  }

  Node? _findNode(List<Node> nodes, String nodeId) {
    for (final node in nodes) {
      if (node.id == nodeId) return node;
      final match = _findNode(node.children, nodeId);
      if (match != null) return match;
    }
    return null;
  }

  String _label(PracticeRound round) =>
      roundLabel(context, round, chapter: round.chapterTitle);

  Future<void> _startNew(
    PracticeScope scope, {
    RoundPaper? repeat,
    bool ask = true,
  }) async {
    final active = scope is QuestionIdsScope
        ? null
        : _rounds.where((r) => r.isActive && r.scope == scope).firstOrNull;
    final l10n = context.l10n;
    if (ask || active != null) {
      final confirmed = await ConfirmationDialog.show(
        context: context,
        title: repeat == null ? l10n.roundNew : l10n.roundRepeat,
        message: active == null
            ? l10n.roundNewMessage(_book!.displayName)
            : l10n.roundReplaceMessage(_label(active)),
        confirmText: l10n.homeRoundStart,
      );
      if (!confirmed || !mounted) return;
    }
    await _practice(
      scope: scope,
      fresh: true,
      parentRoundId: repeat?.round.id,
      questionIds: repeat?.questionIds,
    );
  }

  Future<void> _manageRound(PracticeRound round, RoundAction action) async {
    if (action == RoundAction.start) {
      await _startNew(round.scope);
      return;
    }
    final confirmed = await ConfirmationDialog.show(
      context: context,
      title: context.l10n.roundEnd,
      message: '${_label(round)}\n${context.l10n.roundEndMessage}',
      confirmText: context.l10n.roundEnd,
    );
    if (!confirmed || !mounted) return;
    try {
      await _roundRepo.end(round.id);
      if (mounted) await _loadData();
      if (mounted) widget.onUpdated?.call();
    } catch (_) {
      _reportFailure();
    }
  }

  void _reportFailure() {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(context.l10n.roundFailed)));
  }

  Future<void> _history(PracticeRound round) async {
    if (_openingHistory) return;
    _openingHistory = true;
    try {
      final paper = await _roundRepo.read(round.id);
      final comparison = await previousComparison(_roundRepo, paper);
      if (!mounted) return;
      final action = await showRoundHistory(
        context,
        title: _label(round),
        paper: paper,
        comparison: comparison,
      );
      if (!mounted) return;
      switch (action) {
        case RoundAction.review:
          await _practice(
            scope: round.scope,
            roundId: round.id,
            mode: StudySessionRepository.modePreview,
          );
        case RoundAction.repeat:
          await _startNew(round.scope, repeat: paper, ask: false);
        case RoundAction.retry:
          final ids = [
            for (final id in paper.questionIds)
              if (paper.answers[id]?.isCorrect == false) id,
          ];
          await _practice(
            scope: QuestionIdsScope(ids),
            selectedOrigin: SelectedOrigin.retry,
            parentRoundId: round.id,
          );
        default:
          break;
      }
    } catch (_) {
      _reportFailure();
    } finally {
      _openingHistory = false;
    }
  }

  Future<void> _clearRecords() async {
    final confirmed = await ConfirmationDialog.show(
      context: context,
      title: context.l10n.clearStudyRecords,
      message: context.l10n.clearRecordsMessage,
      confirmText: context.l10n.clear,
      isDestructive: true,
    );
    if (!confirmed || !mounted) return;
    try {
      await _roundRepo.clearBookRecords(widget.bookId);
      if (mounted) await _loadData();
      if (mounted) widget.onUpdated?.call();
    } catch (_) {
      _reportFailure();
    }
  }

  Future<void> _deleteBook(Book book) async {
    final confirmed = await ConfirmationDialog.show(
      context: context,
      title: context.l10n.deleteQuestionBank,
      message: context.l10n.deleteQuestionBankMessage(book.displayName),
      confirmText: context.l10n.confirmDeletion,
      isDestructive: true,
    );

    if (!confirmed || !mounted) return;
    await _bookRepo.deleteBook(book.id);
    await _packageService.deletePackage(book.contentHash);
    if (!mounted) return;
    widget.onUpdated?.call();
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (_loadError != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('GotIt')),
        body: ErrorState(onRetry: _loadData),
      );
    }

    if (_isLoading || _book == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final book = _book!;

    return Scaffold(
      appBar: AppBar(
        leading: _isSearchActive
            ? IconButton(
                key: AppKeys.bookDetailCloseSearchButton,
                icon: const Icon(AppIcons.back),
                tooltip: context.l10n.closeSearchTooltip,
                onPressed: _closeSearch,
              )
            : null,
        title: _isSearchActive
            ? TextField(
                key: AppKeys.bookDetailSearchField,
                controller: _searchController,
                autofocus: true,
                decoration: InputDecoration(
                  hintText: context.l10n.searchQuestionsHint,
                  border: InputBorder.none,
                  suffixIcon: _searchQuery.isEmpty
                      ? null
                      : IconButton(
                          key: AppKeys.bookDetailClearSearchButton,
                          icon: const Icon(AppIcons.close),
                          tooltip: MaterialLocalizations.of(context)
                              .clearButtonTooltip,
                          onPressed: () {
                            _searchController.clear();
                            _updateSearch('');
                          },
                        ),
                ),
                onChanged: _updateSearch,
              )
            : Text(book.displayName),
        actions: [
          if (!_isSearchActive) ...[
            IconButton(
              key: AppKeys.bookDetailSearchButton,
              icon: const Icon(AppIcons.search),
              tooltip: context.l10n.searchTooltip,
              onPressed: () => setState(() => _isSearchActive = true),
            ),
            PopupMenuButton<String>(
              key: AppKeys.bookDetailMoreMenu,
              icon: const Icon(AppIcons.more),
              onSelected: (val) {
                if (val == 'new') _startNew(const BookScope());
                if (val == 'export') exportQuestionBank(context, book);
                if (val == 'clear') _clearRecords();
                if (val == 'delete') _deleteBook(book);
              },
              itemBuilder: (ctx) => [
                PopupMenuItem(
                  key: AppKeys.bookDetailNewRound,
                  value: 'new',
                  child: Text(context.l10n.roundNewAll),
                ),
                PopupMenuItem(
                  key: AppKeys.bookDetailExportBank,
                  value: 'export',
                  child: Text(context.l10n.exportBank),
                ),
                const PopupMenuDivider(),
                PopupMenuItem(
                  key: AppKeys.bookDetailClearRecords,
                  value: 'clear',
                  child: Text(context.l10n.clearRecords),
                ),
                PopupMenuItem(
                  key: AppKeys.bookDetailDeleteBook,
                  value: 'delete',
                  child: Text(
                    context.l10n.deleteQuestionBank,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
      body: _isSearchActive ? _buildSearchBody(theme) : _buildDetails(book),
    );
  }

  Widget _buildDetails(Book book) {
    final l10n = context.l10n;
    final active = _rounds.where((r) => r.isActive).toList();
    final history = _rounds.where((r) => !r.isActive).toList();
    final sections = <Widget>[
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: StudyChoices<_DetailTab>(
          selected: _tab,
          options: [
            StudyOption(
              key: AppKeys.bookDetailActiveTab,
              value: _DetailTab.active,
              label: l10n.roundActive,
            ),
            StudyOption(
              key: AppKeys.bookDetailChaptersTab,
              value: _DetailTab.chapters,
              label: l10n.chapters,
            ),
            StudyOption(
              key: AppKeys.bookDetailHistoryTab,
              value: _DetailTab.history,
              label: l10n.roundHistory,
            ),
          ],
          onChanged: (value) => setState(() => _tab = value),
        ),
      ),
      if (_tab == _DetailTab.active) ...[
        if (active.isNotEmpty) ...[
          _SectionHeader(title: l10n.roundLatest),
          _activeCard(active.first),
          if (active.length > 1) _SectionHeader(title: l10n.roundOthers),
          for (final round in active.skip(1)) _activeCard(round),
        ],
        if (!active.any((r) => r.scope is BookScope))
          AppCard(
            child: RoundTile(
              key: AppKeys.bookDetailPracticeButton,
              label: l10n.wholeBook,
              icon: AppIcons.overview,
              color: Theme.of(context).colorScheme.primary,
              progress: PracticeProgress.empty,
              showProgress: false,
              total: book.totalQuestions,
              actionLabel: history.any((r) => r.scope is BookScope)
                  ? l10n.roundNew
                  : l10n.startPractice,
              onTap: () => _practice(),
              previewKey: AppKeys.bookDetailPreviewButton,
              onPreview: () =>
                  _practice(mode: StudySessionRepository.modePreview),
            ),
          ),
        _SectionHeader(title: l10n.learningOverview),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: Text(
            [
              l10n.questionsChaptersInline(
                book.totalQuestions,
                book.totalNodes,
              ),
              if (book.description?.trim().isNotEmpty ?? false)
                book.description!,
            ].join('\n'),
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ),
        _buildProgress(book.totalQuestions),
      ],
      if (_tab == _DetailTab.chapters) ...[
        if (_nodes.isEmpty)
          Padding(
            padding: const EdgeInsets.all(20),
            child: Text(l10n.noChapters),
          )
        else
          _buildNodeTree(_nodes),
      ],
      if (_tab == _DetailTab.history) ...[
        if (_reviewCounts.everWrong > 0)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: OutlinedButton.icon(
              key: AppKeys.roundAllMistakes,
              style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
              icon: const Icon(AppIcons.reviewMistakes),
              label: Text(l10n.roundAllMistakes),
              onPressed: () => _practice(
                scope: const ReviewScope(ReviewSet.mistakes),
                mode: StudySessionRepository.modePreview,
              ),
            ),
          ),
        if (history.isEmpty)
          Padding(
            padding: const EdgeInsets.all(20),
            child: Text(l10n.roundNoHistory),
          ),
      ],
    ];
    // Build history rows on demand even after years of practice.
    return ListView.builder(
      key: PageStorageKey(_tab),
      padding: const EdgeInsets.only(top: 4, bottom: 40),
      itemCount:
          sections.length + (_tab == _DetailTab.history ? history.length : 0),
      itemBuilder: (context, i) => i < sections.length
          ? sections[i]
          : _historyCard(history[i - sections.length]),
    );
  }

  Widget _activeCard(PracticeRound round) {
    final l10n = context.l10n;
    // Live membership may reach zero while a fixed repeat or reset item keeps
    // this round active.
    final canStartNew = switch (round.scope) {
      QuestionIdsScope() => false,
      ReviewScope(:final set) => _reviewCounts.of(set) > 0,
      _ => true,
    };
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
      child: Column(
        children: [
          RoundTile(
            key: AppKeys.roundTile(round.id),
            label: _label(round),
            total: round.totalQuestions,
            progress: round.progress,
            icon: roundIcon(round.scope),
            color: roundColor(context, round.scope),
            onTap: () => _practice(scope: round.scope, roundId: round.id),
            previewKey: AppKeys.roundPreview(round.id),
            onPreview: () => _practice(
              scope: round.scope,
              roundId: round.id,
              mode: StudySessionRepository.modePreview,
            ),
          ),
          Row(
            children: [
              Expanded(
                child: Text(
                  context.relativeTime(round.lastActiveAt),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              PopupMenuButton<RoundAction>(
                key: AppKeys.roundActions(round.id),
                tooltip: l10n.roundOptions,
                icon: const Icon(AppIcons.more),
                onSelected: (action) => _manageRound(round, action),
                itemBuilder: (_) => [
                  if (canStartNew)
                    PopupMenuItem(
                      key: AppKeys.roundNew,
                      value: RoundAction.start,
                      child: Text(l10n.roundNew),
                    ),
                  PopupMenuItem(
                    key: AppKeys.roundEnd,
                    value: RoundAction.end,
                    child: Text(l10n.roundEnd),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _historyCard(PracticeRound round) {
    final l10n = context.l10n;
    final date = DateTime.fromMillisecondsSinceEpoch(
      round.endedAt ?? round.lastActiveAt,
    );
    final progress = round.progress;
    return AppCard(
      padding: EdgeInsets.zero,
      child: ListTile(
        key: AppKeys.roundTile(round.id),
        title: Text(_label(round)),
        subtitle: Text(
          [
            '${MaterialLocalizations.of(context).formatShortDate(date)} · ${round.isCompleted ? l10n.roundCompleted : l10n.roundEnded}',
            [
              l10n.roundCompletedCount(
                progress.studiedCount,
                round.totalQuestions,
              ),
              if (progress.accuracy case final score?)
                l10n.roundAccuracy(score),
            ].join(' · '),
          ].join('\n'),
        ),
        trailing: const Icon(AppIcons.next),
        onTap: () => _history(round),
      ),
    );
  }

  Widget _buildProgress(int total) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final metrics = [
      MetricCard(
        label: l10n.studied,
        value: '${_progress.studiedCount}/$total',
      ),
      if (_progress.viewedCount > 0)
        MetricCard(label: l10n.viewed, value: '${_progress.viewedCount}'),
      if (_progress.accuracy case final accuracy?) ...[
        MetricCard(
          label: l10n.correct,
          value: '${_progress.correctCount}/${_progress.gradedCount}',
          valueColor: theme.colorScheme.tertiary,
        ),
        MetricCard(
          label: l10n.accuracy,
          value: '$accuracy%',
          valueColor: theme.colorScheme.primary,
        ),
      ],
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Use fewer columns for large text. A mixed bank keeps its four
          // metrics balanced in a square when they do not fit on one line.
          final minWidth = MediaQuery.textScalerOf(context).scale(104);
          final capacity = (constraints.maxWidth + 8) ~/ (minWidth + 8);
          final columns = metrics.length == 4 && capacity == 3
              ? 2
              : capacity.clamp(1, metrics.length);
          final width = (constraints.maxWidth + 8) / columns - 8;
          return Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final metric in metrics)
                SizedBox(width: width, child: metric),
            ],
          );
        },
      ),
    );
  }

  Widget _buildSearchBody(ThemeData theme) {
    return Column(
      children: [
        QuestionSearchScopeBar(
          selectedFields: _searchFields,
          onToggle: _toggleSearchField,
        ),
        const Divider(height: 1),
        Expanded(child: _buildSearchResults(theme)),
      ],
    );
  }

  Widget _buildSearchResults(ThemeData theme) {
    final trimmed = _searchQuery.trim();
    if (trimmed.isEmpty) {
      return EmptyState(
        icon: AppIcons.search,
        title: context.l10n.searchQuestionsHint,
        message: context.l10n.searchQuestionsEmpty,
      );
    }
    if (_isSearching && _searchHits.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_searchHits.isEmpty) {
      return EmptyState(
        icon: AppIcons.noResults,
        title: context.l10n.noResults(_searchQuery),
        message: context.l10n.tryDifferentSearch,
        action: !_searchFields.contains(QuestionSearchField.explanation)
            ? FilledButton.tonal(
                key: AppKeys.questionSearchIncludeExplanation,
                onPressed: _includeExplanationInSearch,
                child: Text(context.l10n.searchAlsoIncludeExplanation),
              )
            : null,
      );
    }

    final terms = tokenizeSearchQuery(_searchQuery);
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      itemCount: _searchHits.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) {
          final countLabel = _searchHasMore
              ? context.l10n.searchResultsTruncated(_searchHits.length)
              : context.l10n.questionCount(_searchHits.length);
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                Text(
                  countLabel,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                if (_searchHits.length > 1)
                  FilledButton.tonalIcon(
                    key: AppKeys.bookDetailPracticeSearchResults,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: () => _practice(
                      selectedOrigin: SelectedOrigin.search,
                      scope: QuestionIdsScope([
                        for (final hit in _searchHits) hit.question.id,
                      ]),
                    ),
                    icon: const Icon(AppIcons.start, size: AppIconSize.inline),
                    label: Text(
                      context.l10n.practiceMatchingQuestions(
                        _searchHits.length,
                      ),
                    ),
                  ),
              ],
            ),
          );
        }

        final hit = _searchHits[index - 1];
        final question = hit.question;
        final chapterTitle = _findNode(_nodes, question.nodeId)?.displayTitle;
        return QuestionSearchResultTile(
          hit: hit,
          terms: terms,
          answer: _answersByQuestion[question.id],
          chapterTitle: chapterTitle,
          tileKey: AppKeys.bookDetailSearchResult(question.id),
          onTap: () => _practice(
            scope: QuestionIdsScope([question.id]),
            selectedOrigin: SelectedOrigin.search,
          ),
        );
      },
    );
  }

  Widget _buildNodeTree(List<Node> nodes, [int depth = 0, String? parentId]) {
    return Column(
      key: depth == 0
          ? AppKeys.bookDetailChaptersTree
          : (parentId != null ? AppKeys.bookDetailNodeSubtree(parentId) : null),
      children: nodes.map((node) {
        final hasChildren = node.children.isNotEmpty;
        final round = _chapters[node.id];
        final progress = round?.progress ?? _nodeProgress[node.id];

        if (hasChildren) {
          return _ChapterNodeExpansionTile(
            key: AppKeys.bookDetailNodeTile(node.id),
            node: node,
            depth: depth,
            bookId: widget.bookId,
            progress: progress,
            round: round,
            onRefresh: _loadData,
            buildSubtree: _buildNodeTree,
          );
        } else {
          return ListTile(
            key: AppKeys.bookDetailNodeTile(node.id),
            contentPadding: EdgeInsets.only(
              left: 16.0 + (depth.clamp(0, 4) * 16.0),
              right: 16,
            ),
            title: Text(node.displayTitle),
            subtitle: _ChapterSubtitle(
              questionCount: round?.totalQuestions ?? node.questionCount,
              progress: progress,
              round: round,
            ),
            trailing: const Icon(AppIcons.next, size: AppIconSize.list),
            onTap: () {
              _practice(scope: ChapterScope(node.id));
            },
          );
        }
      }).toList(),
    );
  }
}

class _ChapterNodeExpansionTile extends StatefulWidget {
  final Node node;
  final int depth;
  final int bookId;
  final PracticeProgress? progress;
  final PracticeRound? round;
  final VoidCallback onRefresh;
  final Widget Function(List<Node> nodes, int depth, String? parentId)
  buildSubtree;

  const _ChapterNodeExpansionTile({
    super.key,
    required this.node,
    required this.depth,
    required this.bookId,
    required this.progress,
    required this.round,
    required this.onRefresh,
    required this.buildSubtree,
  });

  @override
  State<_ChapterNodeExpansionTile> createState() =>
      _ChapterNodeExpansionTileState();
}

class _ChapterNodeExpansionTileState extends State<_ChapterNodeExpansionTile> {
  bool _isExpanded = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final node = widget.node;
    final depth = widget.depth;

    return ExpansionTile(
      key: PageStorageKey('expansion_${node.id}'),
      onExpansionChanged: (expanded) {
        setState(() {
          _isExpanded = expanded;
        });
      },
      tilePadding: EdgeInsets.only(
        left: 16.0 + (depth.clamp(0, 4) * 16.0),
        right: 16,
      ),
      title: Text(
        node.displayTitle,
        style: TextStyle(
          fontWeight: depth == 0 ? FontWeight.bold : FontWeight.w500,
        ),
      ),
      subtitle: _ChapterSubtitle(
        questionCount: widget.round?.totalQuestions ?? node.questionCount,
        progress: widget.progress,
        round: widget.round,
      ),
      trailing: AnimatedRotation(
        turns: _isExpanded ? 0.5 : 0.0,
        duration: const Duration(milliseconds: 200),
        child: Icon(
          key: AppKeys.bookDetailNodeExpandIcon(node.id),
          AppIcons.expand,
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
      children: [
        if (node.questionCount > 0)
          Padding(
            padding: EdgeInsets.only(
              left: 16.0 + ((depth + 1).clamp(0, 4) * 16.0),
              right: 16.0,
              top: 4.0,
              bottom: 6.0,
            ),
            child: Material(
              color: theme.colorScheme.primaryContainer.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(12),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                key: AppKeys.bookDetailNodePracticeAll(node.id),
                onTap: () {
                  PracticeScreen.open(
                    context,
                    bookId: widget.bookId,
                    scope: ChapterScope(node.id),
                  ).then((_) => widget.onRefresh());
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 11,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        AppIcons.start,
                        size: AppIconSize.inline,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          context.l10n.practiceAllChapter,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primary.withValues(
                            alpha: 0.12,
                          ),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          context.l10n.testQuestionCountQs(node.questionCount),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.primary,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Icon(
                        AppIcons.forward,
                        size: AppIconSize.caption,
                        color: theme.colorScheme.primary,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        widget.buildSubtree(node.children, depth + 1, node.id),
      ],
    );
  }
}

class _ChapterSubtitle extends StatelessWidget {
  final int questionCount;
  final PracticeProgress? progress;
  final PracticeRound? round;

  const _ChapterSubtitle({
    required this.questionCount,
    required this.progress,
    required this.round,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final studied = progress?.studiedCount ?? 0;
    final style = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    if (studied == 0 && round == null) {
      return Text(context.l10n.questionCount(questionCount), style: style);
    }

    final accuracy = progress?.accuracy;
    final summary = accuracy != null && progress?.viewedCount == 0
        ? context.l10n.answeredAccuracy(studied, questionCount, accuracy)
        : context.l10n.studiedProgress(studied, questionCount);
    final ratio = questionCount > 0
        ? (studied / questionCount).clamp(0.0, 1.0)
        : 0.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          round == null
              ? context.l10n.roundPrevious
              : [
                  context.l10n.roundNumber(round!.number),
                  if (round!.isCompleted) context.l10n.roundCompleted,
                  if (!round!.isActive && !round!.isCompleted)
                    context.l10n.roundEnded,
                ].join(' · '),
          style: style,
        ),
        Text(summary, style: style),
        const SizedBox(height: 6),
        ExcludeSemantics(
          child: LinearProgressIndicator(
            value: ratio,
            minHeight: 4,
            borderRadius: BorderRadius.circular(2),
            stopIndicatorRadius: 0,
            backgroundColor: theme.colorScheme.surfaceContainerHighest,
          ),
        ),
      ],
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;

  const _SectionHeader({required this.title});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 20, right: 20, top: 20, bottom: 8),
      child: Text(
        title,
        style: Theme.of(context).textTheme.titleMedium
            ?.copyWith(fontWeight: FontWeight.bold),
      ),
    );
  }
}
