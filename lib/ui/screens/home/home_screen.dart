import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config/app_environment.dart';
import '../../../core/constants/app_keys.dart';
import '../../../core/theme/app_icons.dart';
import '../../../data/models/book.dart';
import '../../../data/models/practice_progress.dart';
import '../../../data/models/practice_round.dart';
import '../../../data/models/practice_scope.dart';
import '../../../data/repositories/book_repository.dart';
import '../../../data/repositories/practice_round_repository.dart';
import '../../../data/repositories/review_repository.dart';
import '../../../data/repositories/study_session_repository.dart';
import '../../../data/repositories/user_answer_repository.dart';
import '../../../domain/services/package_service.dart';
import '../../../l10n/l10n.dart';
import '../../common/backup_actions.dart';
import '../../common/library_task.dart';
import '../../common/empty_state.dart';
import '../../common/error_state.dart';
import '../../common/app_card.dart';
import '../../common/round_labels.dart';
import '../../common/round_tile.dart';
import '../../common/study_controls.dart';
import '../book_detail/book_detail_screen.dart';
import '../practice/practice_screen.dart';
import 'import_feedback.dart';

/// Each card opens its most recent active round, scoped to the selected
/// filter. Long press or use the overflow button for other scopes and preview.
class HomeScreen extends StatefulWidget {
  final BookRepository bookRepository;
  final ReviewRepository? reviewRepository;
  final PackageService packageService;
  final UserAnswerRepository? userAnswerRepository;
  final DemoSeedPort? demoSeeder;
  final Listenable? refreshSignal;

  const HomeScreen({
    super.key,
    required this.bookRepository,
    required this.packageService,
    this.reviewRepository,
    this.userAnswerRepository,
    this.demoSeeder,
    this.refreshSignal,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties
      ..add(
        FlagProperty(
          'demoSeeding',
          value: demoSeeder != null,
          ifTrue: 'demo seeding',
        ),
      )
      ..add(
        FlagProperty(
          'hasRefreshSignal',
          value: refreshSignal != null,
          ifTrue: 'refreshable',
        ),
      );
  }
}

class _HomeScreenState extends State<HomeScreen> {
  late final UserAnswerRepository _userAnswerRepository;
  late final ReviewRepository _reviews;
  late final PracticeRoundRepository _rounds;
  // The sheet has its own route and can remain open across tab switches.
  final _summaryRevision = ValueNotifier<int>(0);
  int _generation = 0;
  bool _summariesReady = false;
  ReviewSet? _filter;

  List<Book> _books = [];
  // Search replaces the visible list, but the title always counts the library.
  int? _libraryCount;
  Map<int, List<PracticeRound>> _activeRounds = {};
  Map<(int, PracticeScope), int> _lastNumbers = {};
  Map<int, ReviewCounts> _counts = {};
  Map<int, PracticeProgress> _progressSummaries = {};

  bool _isLoading = true;
  String _searchQuery = '';
  bool _isSearchActive = false;
  final TextEditingController _searchController = TextEditingController();

  String? _loadError;

  @override
  void initState() {
    super.initState();
    final database = widget.bookRepository.database;
    _userAnswerRepository =
        widget.userAnswerRepository ?? UserAnswerRepository(database);
    _reviews = widget.reviewRepository ?? ReviewRepository(database);
    _rounds = PracticeRoundRepository(database);
    widget.refreshSignal?.addListener(_loadData);
    _loadData();
  }

  @override
  void didUpdateWidget(HomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshSignal != widget.refreshSignal) {
      oldWidget.refreshSignal?.removeListener(_loadData);
      widget.refreshSignal?.addListener(_loadData);
    }
  }

  @override
  void dispose() {
    widget.refreshSignal?.removeListener(_loadData);
    _summaryRevision.dispose();
    _searchController.dispose();
    super.dispose();
  }

  /// Reloads silently over the current content; the spinner is shown only
  /// before the first load and when retrying after an error.
  Future<void> _loadData({bool searchOnly = false}) async {
    final generation = ++_generation;
    final query = _searchQuery;
    if (!searchOnly) _summariesReady = false;
    if (_loadError != null) {
      setState(() {
        _isLoading = true;
        _loadError = null;
      });
    }
    try {
      final books = await widget.bookRepository.getBooks(query: query);
      if (!mounted || generation != _generation) return;
      // Keep name search independent of the size of the learner's history.
      // A refresh invalidates these summaries even while search is open.
      if (_summariesReady) {
        setState(() => _books = books);
        return;
      }
      final (rounds, numbers, counts) = await (
        _rounds.list(active: true),
        _rounds.lastNumbers(),
        _reviews.getCounts(),
      ).wait;
      if (!mounted || generation != _generation) return;
      final progressMap = await _userAnswerRepository.getProgressSummaries(
        counts.keys.toList(),
      );
      if (!mounted || generation != _generation) return;
      final byBook = <int, List<PracticeRound>>{};
      for (final round in rounds) {
        (byBook[round.bookId] ??= []).add(round);
      }
      setState(() {
        _books = books;
        _libraryCount = counts.length;
        _summariesReady = true;
        _activeRounds = byBook;
        _lastNumbers = numbers;
        _counts = counts;
        _progressSummaries = progressMap;
        _isLoading = false;
      });
      _summaryRevision.value++;
    } catch (error) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _isLoading = false;
        _libraryCount = null;
        _summariesReady = false;
        _loadError = '$error';
      });
    }
  }

  Future<void> _seedDemoPackages() async {
    final seeder = widget.demoSeeder;
    if (seeder == null) return;
    await loadDemoBanks(context, seeder);
    if (mounted) await _loadData();
  }

  void _showHelp() {
    showDialog<void>(
      context: context,
      builder: (dialog) => AlertDialog(
        scrollable: true,
        title: Text(dialog.l10n.homeHelpTitle),
        content: SelectableText(dialog.l10n.homeHelpBody),
        actions: [
          TextButton(
            key: AppKeys.libraryResultClose,
            onPressed: () => Navigator.pop(dialog),
            child: Text(dialog.l10n.close),
          ),
        ],
      ),
    );
  }

  Future<void> _importPackage() async {
    final l10n = context.l10n;
    final results = await runLibraryTask(
      context,
      l10n.selectingFile,
      (status) => widget.packageService.pickAndImport(
        dialogTitle: l10n.importPackageTooltip,
        onProgress: (phase, progress) =>
            status.update(importPhaseLabel(l10n, phase), progress),
      ),
    );
    if (!mounted || results == null || results.isEmpty) return;
    if (results.any((result) => result.isSuccess || result.isDuplicate)) {
      _filter = null;
      if (_searchQuery.isNotEmpty) {
        _closeSearch();
      } else {
        _loadData();
      }
    }
    String message(ImportResult result) => importFeedback(l10n, result);
    if (results.length == 1 && !results.single.isFailure) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message(results.single))));
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(l10n.importComplete),
        content: Text(results.map(message).join('\n\n')),
        actions: [
          TextButton(
            key: AppKeys.homeCloseImportResults,
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.close),
          ),
        ],
      ),
    );
  }

  Future<void> _openBookDetail(Book book) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => BookDetailScreen(
          bookId: book.id,
          onUpdated: _loadData,
          refreshSignal: widget.refreshSignal,
        ),
      ),
    );
    if (mounted) await _loadData();
  }

  PracticeRound? _activeFor(int bookId, PracticeScope? scope) {
    final rounds = _activeRounds[bookId];
    if (rounds == null) return null;
    if (scope == null) return rounds.firstOrNull;
    return rounds.where((round) => round.scope == scope).firstOrNull;
  }

  String _actionLabel(PracticeRound? round, int? lastNumber) {
    final strings = context.l10n;
    if (round != null) return strings.roundContinue;
    return lastNumber == null ? strings.homeRoundStart : strings.roundNew;
  }

  String _scopeTitle(String name, PracticeRound? round, int? lastNumber) {
    if (round != null) return roundLabel(context, round);
    if (lastNumber == null) return name;
    return '$name · ${context.l10n.roundNumber(lastNumber + 1)}';
  }

  Future<void> _practice(
    Book book,
    PracticeScope scope, {
    PracticeRound? round,
    bool preview = false,
  }) async {
    await PracticeScreen.open(
      context,
      bookId: book.id,
      scope: scope,
      roundId: preview ? null : round?.id,
      mode: preview
          ? StudySessionRepository.modePreview
          : StudySessionRepository.modePractice,
    );
    if (mounted) await _loadData();
  }

  void _showBookActionsSheet(Book book) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => ListenableBuilder(
        listenable: _summaryRevision,
        builder: (sheet, _) {
          final theme = Theme.of(sheet);
          final strings = sheet.l10n;
          final counts = _counts[book.id] ?? ReviewCounts.empty;
          Future<void> updateAfter(Future<void> action) async {
            await action;
            if (!sheet.mounted || !mounted) return;
            if (!_books.any((b) => b.id == book.id) || _loadError != null) {
              if (ModalRoute.of(sheet)?.isCurrent ?? false) {
                Navigator.of(sheet).pop();
              }
            }
          }

          Widget row(
            PracticeScope scope,
            String title,
            int count,
            Key key,
            Key previewKey, {
            int? previewCount,
          }) {
            final round = _activeFor(book.id, scope);
            final last = _lastNumbers[(book.id, scope)];
            final enabled = round != null || count > 0;
            return RoundTile(
              key: key,
              label: enabled ? _scopeTitle(title, round, last) : title,
              actionLabel: enabled ? _actionLabel(round, last) : null,
              progress: round?.progress ?? PracticeProgress.empty,
              total: round?.totalQuestions ?? count,
              icon: roundIcon(scope),
              color: roundColor(sheet, scope),
              showAccuracy: false,
              showProgress: round != null,
              onTap: enabled
                  ? () => updateAfter(_practice(book, scope, round: round))
                  : null,
              previewKey: previewKey,
              previewLabel: title,
              onPreview: (previewCount ?? count) == 0
                  ? null
                  : () => updateAfter(_practice(book, scope, preview: true)),
            );
          }

          return SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              book.displayName,
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              [
                                strings.questionCount(book.totalQuestions),
                                strings.homePending(counts.mistakes),
                                strings.homeStarred(counts.starred),
                              ].join(' · '),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        key: AppKeys.sheetClose,
                        icon: const Icon(AppIcons.close),
                        tooltip: strings.close,
                        onPressed: () => Navigator.of(sheet).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Divider(),
                  row(
                    const BookScope(),
                    strings.wholeBook,
                    book.totalQuestions,
                    AppKeys.sheetStartPractice,
                    AppKeys.sheetPreviewFlashcards,
                  ),
                  row(
                    const ReviewScope(ReviewSet.mistakes),
                    strings.reviewMistakes,
                    counts.mistakes,
                    AppKeys.sheetStartMistakes,
                    AppKeys.sheetPreviewMistakes,
                    previewCount: counts.everWrong,
                  ),
                  row(
                    const ReviewScope(ReviewSet.starred),
                    strings.reviewStarred,
                    counts.starred,
                    AppKeys.sheetStartStarred,
                    AppKeys.sheetPreviewStarred,
                  ),
                  const Divider(),
                  ListTile(
                    key: AppKeys.sheetViewDetails,
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(AppIcons.chapters),
                    title: Text(strings.viewDetailsChapters),
                    trailing: const Icon(AppIcons.next, size: AppIconSize.list),
                    onTap: () => updateAfter(_openBookDetail(book)),
                  ),
                  ListTile(
                    key: AppKeys.sheetExportBank,
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(AppIcons.exportFile),
                    title: Text(strings.exportBank),
                    onTap: () {
                      Navigator.of(sheet).pop();
                      exportQuestionBank(context, book);
                    },
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _updateSearch(String query) {
    setState(() => _searchQuery = query);
    _loadData(searchOnly: true);
  }

  void _closeSearch() {
    _searchController.clear();
    setState(() {
      _isSearchActive = false;
      _searchQuery = '';
    });
    _loadData();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: _isSearchActive
            ? IconButton(
                key: AppKeys.homeCloseSearchButton,
                icon: const Icon(AppIcons.back),
                tooltip: context.l10n.closeSearchTooltip,
                onPressed: _closeSearch,
              )
            : null,
        title: _isSearchActive
            ? TextField(
                key: AppKeys.homeSearchField,
                controller: _searchController,
                autofocus: true,
                decoration: InputDecoration(
                  hintText: context.l10n.searchQuestionBanksHint,
                  border: InputBorder.none,
                  suffixIcon: _searchQuery.isEmpty
                      ? null
                      : IconButton(
                          key: AppKeys.homeClearSearchButton,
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
            : _buildLibraryTitle(),
        actions: [
          if (!_isSearchActive)
            IconButton(
              key: AppKeys.homeSearchButton,
              icon: const Icon(AppIcons.search),
              tooltip: context.l10n.searchTooltip,
              onPressed: () {
                setState(() => _isSearchActive = true);
              },
            ),
          IconButton(
            key: AppKeys.homeImportButton,
            icon: const Icon(AppIcons.importFile),
            tooltip: context.l10n.importPackageTooltip,
            onPressed: _importPackage,
          ),
        ],
      ),
      body: RefreshIndicator(onRefresh: _loadData, child: _buildBody()),
    );
  }

  Widget _buildLibraryTitle() {
    final theme = Theme.of(context);
    final strings = context.l10n;
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(strings.navLibrary),
          if (_libraryCount case final count?) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: ShapeDecoration(
                color: theme.colorScheme.surfaceContainerHighest,
                shape: const StadiumBorder(),
              ),
              child: Text(
                '$count',
                key: AppKeys.homeBankCount,
                semanticsLabel: '${strings.total} $count',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_loadError != null) {
      return ErrorState(onRetry: _loadData);
    }
    if (_isLoading && _books.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_books.isEmpty) {
      if (_searchQuery.isNotEmpty) {
        return EmptyState(
          icon: AppIcons.noResults,
          title: context.l10n.noResults(_searchQuery),
          message: context.l10n.tryDifferentSearch,
        );
      }
      final supportsDemo = widget.demoSeeder != null;
      return EmptyState(
        icon: AppIcons.bank,
        title: context.l10n.readyToPractice,
        message: supportsDemo
            ? context.l10n.readyToPracticeMessage
            : context.l10n.readyToPracticePureMessage,
        action: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (supportsDemo) ...[
              FilledButton.icon(
                key: AppKeys.homeSeedDemoButton,
                onPressed: _seedDemoPackages,
                icon: const Icon(AppIcons.demoBanks),
                label: Text(context.l10n.loadDemoBanks),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                key: AppKeys.homeImportFromFileButton,
                onPressed: _importPackage,
                icon: const Icon(AppIcons.importFile),
                label: Text(context.l10n.importFromFile),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ] else
              FilledButton.icon(
                key: AppKeys.homeImportFromFileButton,
                onPressed: _importPackage,
                icon: const Icon(AppIcons.importFile),
                label: Text(context.l10n.importFromFile),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            const SizedBox(height: 8),
            TextButton(
              key: AppKeys.homeRestoreBackup,
              onPressed: () => restoreLibrary(context),
              child: Text(
                context.l10n.restoreBackup,
                textAlign: TextAlign.center,
              ),
            ),
            TextButton(
              key: AppKeys.homeImportHelp,
              onPressed: _showHelp,
              child: Text(
                context.l10n.homeHelpTitle,
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      );
    }

    final filter = _filter;
    final scope = filter == null ? null : ReviewScope(filter);
    final visible = [
      for (final book in _books)
        if (filter == null ||
            (_counts[book.id]?.of(filter) ?? 0) > 0 ||
            _activeFor(book.id, scope) != null)
          book,
    ];
    final mistakes = filter == ReviewSet.mistakes;
    final strings = context.l10n;
    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(top: 4, bottom: 20),
      itemCount: visible.isEmpty ? 2 : visible.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) return _buildFilters();
        if (visible.isEmpty) {
          if (_searchQuery.isNotEmpty) {
            return EmptyState(
              icon: AppIcons.noResults,
              title: strings.noResults(_searchQuery),
              message: strings.tryDifferentSearch,
            );
          }
          return EmptyState(
            icon: mistakes ? AppIcons.complete : AppIcons.star,
            title: mistakes ? strings.noMistakes : strings.noStarred,
            message: mistakes
                ? strings.noMistakesMessage
                : strings.noStarredMessage,
          );
        }
        return _buildBookCard(visible[index - 1], scope);
      },
    );
  }

  Widget _buildFilters() {
    var mistakes = 0;
    var starred = 0;
    for (final book in _books) {
      final counts = _counts[book.id] ?? ReviewCounts.empty;
      mistakes += counts.mistakes;
      starred += counts.starred;
    }
    final strings = context.l10n;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: StudyChoices<ReviewSet?>(
        selected: _filter,
        options: [
          StudyOption(
            key: AppKeys.homeFilterAll,
            value: null,
            label: strings.homeFilterAll,
          ),
          StudyOption(
            key: AppKeys.reviewSegmentMistakes,
            value: ReviewSet.mistakes,
            label: '${strings.reviewMistakes} ($mistakes)',
          ),
          StudyOption(
            key: AppKeys.reviewSegmentStarred,
            value: ReviewSet.starred,
            label: '${strings.reviewStarred} ($starred)',
          ),
        ],
        onChanged: (value) => setState(() => _filter = value),
      ),
    );
  }

  String _progressLabel(PracticeProgress? progress, int total) {
    final l10n = context.l10n;
    if (progress == null || progress.studiedCount == 0) return l10n.notStarted;
    final accuracy = progress.accuracy;
    if (accuracy == null) {
      return l10n.studiedProgress(progress.studiedCount, total);
    }
    if (progress.viewedCount == 0) {
      return l10n.answeredAccuracy(progress.gradedCount, total, accuracy);
    }
    return [
      l10n.studiedProgress(progress.studiedCount, total),
      l10n.gradedAccuracy(
        progress.correctCount,
        progress.gradedCount,
        accuracy,
      ),
    ].join(' · ');
  }

  Widget _buildBookCard(Book book, ReviewScope? filter) {
    final theme = Theme.of(context);
    final strings = context.l10n;
    final round = _activeFor(book.id, filter);
    final scope = round?.scope ?? filter ?? const BookScope();
    final last = _lastNumbers[(book.id, scope)];
    // Never divide a saved round's progress by a changing live set size.
    final total =
        round?.totalQuestions ??
        (filter == null
            ? book.totalQuestions
            : _counts[book.id]!.of(filter.set));
    final progress =
        round?.progress ??
        (filter == null && last == null ? _progressSummaries[book.id] : null);
    final studied = progress?.studiedCount ?? 0;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final lastActivity = progress?.lastAnsweredAt ?? 0;
    final meta = [
      if (filter == null) ...[
        strings.chapterCount(book.totalNodes),
        strings.questionCount(book.totalQuestions),
      ] else
        strings.questionCount(total),
      if (studied > 0 && lastActivity > 0) context.relativeTime(lastActivity),
    ].join(' · ');

    // On the first whole-bank pass the title already identifies the paper.
    // Mention a scope only when it changes where a tap will take the learner.
    final label = switch (round) {
      null => last == null ? null : strings.startRoundNumber(last + 1),
      PracticeRound(scope: BookScope(), number: 1) => null,
      PracticeRound(scope: BookScope()) => strings.roundNumber(round.number),
      _ => roundLabel(context, round),
    };
    final hasProgress = studied > 0 && total > 0;
    final hint = _actionLabel(round, last);
    return AppCard(
      key: AppKeys.bookCard(book.id),
      padding: const EdgeInsets.fromLTRB(16, 12, 10, 12),
      onTap: () => _practice(book, scope, round: round),
      onLongPress: () => _showBookActionsSheet(book),
      child: Semantics(
        hint: hint,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        book.displayName,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                          height: 1.3,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Text(meta, style: muted),
                    ],
                  ),
                ),
                IconButton(
                  key: AppKeys.bookQuickActions(book.id),
                  icon: const Icon(AppIcons.more, size: AppIconSize.list),
                  color: theme.colorScheme.onSurfaceVariant,
                  tooltip: strings.quickActions,
                  onPressed: () => _showBookActionsSheet(book),
                ),
              ],
            ),
            if (hasProgress || label != null)
              Padding(
                padding: const EdgeInsets.only(top: 10, right: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (hasProgress) ...[
                      LinearProgressIndicator(
                        value: (studied / total).clamp(0.0, 1.0),
                        minHeight: 4,
                        borderRadius: BorderRadius.circular(3),
                        backgroundColor:
                            theme.colorScheme.surfaceContainerHighest,
                        color: roundColor(context, scope),
                      ),
                      const SizedBox(height: 7),
                    ],
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        if (label != null) Text(label, style: muted),
                        if (hasProgress)
                          Text(
                            label == null
                                ? _progressLabel(progress, total)
                                : strings.roundCompletedCount(studied, total),
                            style: muted,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
