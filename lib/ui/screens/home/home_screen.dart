import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/config/app_environment.dart';
import '../../../core/constants/app_keys.dart';
import '../../../core/theme/app_icons.dart';
import '../../../data/database/app_database.dart';
import '../../../data/models/book.dart';
import '../../../data/models/practice_scope.dart';
import '../../../data/models/study_session.dart';
import '../../../data/repositories/book_repository.dart';
import '../../../data/repositories/study_session_repository.dart';
import '../../../data/repositories/user_answer_repository.dart';
import '../../../domain/services/package_service.dart';
import '../../../l10n/l10n.dart';
import '../../common/confirmation_dialog.dart';
import '../../common/empty_state.dart';
import '../../common/error_state.dart';
import '../../common/app_card.dart';
import '../book_detail/book_detail_screen.dart';
import '../practice/practice_screen.dart';

/// The library: the user's question banks with progress, accuracy, and recency,
/// each one tap away from practice (ADR-0018).
///
/// - Tapping a card continues the book's most recent practice session in its
///   own scope, or starts a whole-book session.
/// - Secondary actions (Preview, Details, Delete) live in the quick-actions
///   sheet, opened from the overflow button or a long press.
class HomeScreen extends StatefulWidget {
  final BookRepository bookRepository;
  final StudySessionRepository sessionRepository;
  final PackageService packageService;
  final UserAnswerRepository? userAnswerRepository;
  final DemoSeedPort? demoSeeder;
  final Listenable? refreshSignal;

  const HomeScreen({
    super.key,
    required this.bookRepository,
    required this.sessionRepository,
    required this.packageService,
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

  List<Book> _books = [];
  // Search replaces the visible list, but the title always counts the library.
  int? _libraryCount;
  Map<int, StudySession> _activePractice = {};
  Map<int, BookProgressSummary> _progressSummaries = {};

  bool _isLoading = true;
  String _searchQuery = '';
  bool _isSearchActive = false;
  final TextEditingController _searchController = TextEditingController();

  // Import state
  bool _isImporting = false;
  String _importStatus = '';
  String? _loadError;
  double? _importProgress;

  @override
  void initState() {
    super.initState();
    final database = widget.userAnswerRepository == null
        ? context.read<AppDatabase>()
        : null;
    _userAnswerRepository =
        widget.userAnswerRepository ?? UserAnswerRepository(database!);
    widget.refreshSignal?.addListener(_loadData);
    _loadData();
  }

  @override
  void dispose() {
    widget.refreshSignal?.removeListener(_loadData);
    _searchController.dispose();
    super.dispose();
  }

  String _importPhaseLabel(ImportPhase phase) {
    switch (phase) {
      case ImportPhase.readingFile:
        return context.l10n.readingPackage;
      case ImportPhase.verifying:
        return context.l10n.verifyingPackage;
      case ImportPhase.saving:
        return context.l10n.savingQuestions;
      case ImportPhase.complete:
        return context.l10n.importComplete;
    }
  }

  /// Reloads silently over the current content; the spinner is shown only
  /// before the first load and when retrying after an error.
  Future<void> _loadData() async {
    final query = _searchQuery;
    if (_loadError != null) {
      setState(() {
        _isLoading = true;
        _loadError = null;
      });
    }
    try {
      final books = await widget.bookRepository.getBooks(query: query);

      final bookIds = books.map((b) => b.id).toList();

      final results = await Future.wait<Object>([
        widget.sessionRepository.getLatestActivePractice(bookIds),
        _userAnswerRepository.getProgressSummaries(bookIds),
      ]);

      final sessions = results[0] as Map<int, StudySession>;
      final progressMap = results[1] as Map<int, BookProgressSummary>;

      if (!mounted || query != _searchQuery) return;
      setState(() {
        _books = books;
        if (query.isEmpty) _libraryCount = books.length;
        _activePractice = sessions;
        _progressSummaries = progressMap;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted || query != _searchQuery) return;
      setState(() {
        _isLoading = false;
        _libraryCount = null;
        _loadError = '$error';
      });
    }
  }

  Future<void> _seedDemoPackages() async {
    final seeder = widget.demoSeeder;
    if (seeder == null) return;

    setState(() {
      _isImporting = true;
      _importStatus = context.l10n.loadingDemoBanks;
      _importProgress = 0.0;
    });

    final successCount = await seeder.seedDemoPackages(
      onProgress: (phase, progress) {
        if (mounted) {
          setState(() {
            _importStatus = _importPhaseLabel(phase);
            _importProgress = progress;
          });
        }
      },
    );

    if (!mounted) return;
    setState(() => _isImporting = false);

    await _loadData();

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        content: Text(context.l10n.demoLoaded(successCount)),
      ),
    );
  }

  Future<void> _importPackage() async {
    setState(() {
      _isImporting = true;
      _importStatus = context.l10n.selectingFile;
      _importProgress = null;
    });

    final results = await widget.packageService.pickAndImport(
      dialogTitle: context.l10n.importPackageTooltip,
      onProgress: (phase, progress) {
        if (mounted) {
          setState(() {
            _importStatus = _importPhaseLabel(phase);
            _importProgress = progress;
          });
        }
      },
    );

    if (!mounted) return;
    setState(() => _isImporting = false);

    if (results.isEmpty) return;
    if (results.any((result) => result.isSuccess || result.isDuplicate)) {
      _loadData();
    }
    final l10n = context.l10n;
    String message(ImportResult result) => switch (result.status) {
      ImportStatus.success => l10n.importedSuccess(result.packageName),
      ImportStatus.duplicate => l10n.alreadyInLibrary(result.packageName),
      ImportStatus.failure => l10n.importFailed(result.errorMessage ?? ''),
      ImportStatus.cancelled => '',
    };
    if (results.length == 1) {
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

  Future<void> _deleteBook(Book book) async {
    final confirmed = await ConfirmationDialog.show(
      context: context,
      title: context.l10n.deleteQuestionBank,
      message: context.l10n.deleteBookAllProgress(book.displayName),
      confirmText: context.l10n.delete,
      isDestructive: true,
    );

    if (confirmed) {
      await widget.bookRepository.deleteBook(book.id);
      await widget.packageService.deletePackage(book.contentHash);
      _loadData();
    }
  }

  void _openBookDetail(Book book) {
    Navigator.of(context)
        .push(
          MaterialPageRoute(
            builder: (_) =>
                BookDetailScreen(bookId: book.id, onUpdated: _loadData),
          ),
        )
        .then((_) => _loadData());
  }

  Future<void> _startPractice(Book book) async {
    await PracticeScreen.open(
      context,
      bookId: book.id,
      scope: _activePractice[book.id]?.scope ?? const BookScope(),
    );
    if (mounted) _loadData();
  }

  Future<void> _startPreview(Book book) async {
    await PracticeScreen.open(
      context,
      bookId: book.id,
      mode: StudySessionRepository.modePreview,
    );
    if (mounted) _loadData();
  }

  void _showBookActionsSheet(Book book) {
    final theme = Theme.of(context);
    final practiceSession = _activePractice[book.id];
    final hasActivePractice = practiceSession != null;
    final progress = _progressSummaries[book.id];

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: theme.colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.only(top: 12, bottom: 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Top drag pill
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.onSurfaceVariant.withValues(
                        alpha: 0.3,
                      ),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                // Sheet header: Book overview
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 4,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        book.displayName,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        (progress != null && progress.answeredCount > 0)
                            ? context.l10n.answeredProgress(
                                book.totalQuestions,
                                progress.answeredCount,
                                (progress.answeredCount /
                                        (book.totalQuestions > 0
                                            ? book.totalQuestions
                                            : 1) *
                                        100)
                                    .round(),
                              )
                            : context.l10n.questionsChapters(
                                book.totalQuestions,
                                book.totalNodes,
                              ),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                const Divider(height: 1),

                // Action items
                ListTile(
                  key: AppKeys.sheetStartPractice,
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      AppIcons.start,
                      color: theme.colorScheme.primary,
                      size: AppIconSize.list,
                    ),
                  ),
                  title: Text(
                    hasActivePractice
                        ? context.l10n.resumePractice
                        : context.l10n.startPractice,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: hasActivePractice
                      ? Text(
                          context.l10n.questionOf(
                            practiceSession.currentIndex + 1,
                            practiceSession.totalQuestions,
                          ),
                          style: TextStyle(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        )
                      : null,
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _startPractice(book);
                  },
                ),
                ListTile(
                  key: AppKeys.sheetPreviewFlashcards,
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.tertiaryContainer,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      AppIcons.preview,
                      color: theme.colorScheme.tertiary,
                      size: AppIconSize.list,
                    ),
                  ),
                  title: Text(
                    context.l10n.previewFlashcards,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    context.l10n.previewFlashcardsSubtitle,
                    style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                  ),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _startPreview(book);
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  key: AppKeys.sheetViewDetails,
                  leading: const Icon(AppIcons.details),
                  title: Text(context.l10n.viewDetailsChapters),
                  trailing: const Icon(AppIcons.next, size: AppIconSize.list),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _openBookDetail(book);
                  },
                ),
                ListTile(
                  key: AppKeys.sheetDeleteBook,
                  leading: Icon(
                    AppIcons.delete,
                    color: theme.colorScheme.error,
                  ),
                  title: Text(
                    context.l10n.deleteQuestionBank,
                    style: TextStyle(
                      color: theme.colorScheme.error,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _deleteBook(book);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _updateSearch(String query) {
    setState(() => _searchQuery = query);
    _loadData();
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
                  hintText: context.l10n.searchBooksHint,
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
      body: Stack(
        children: [
          RefreshIndicator(onRefresh: _loadData, child: _buildBody()),
          if (_isImporting) _buildImportOverlay(),
        ],
      ),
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
          ],
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.only(top: 4, bottom: 20),
      children: [
        ..._books.map((book) {
          final progress = _progressSummaries[book.id];

          return Dismissible(
            key: ValueKey(book.id),
            direction: DismissDirection.endToStart,
            background: Container(
              color: Theme.of(context).colorScheme.error,
              alignment: Alignment.centerRight,
              padding: const EdgeInsets.only(right: 24),
              child: const Icon(
                AppIcons.delete,
                color: Colors.white,
                size: AppIconSize.action,
              ),
            ),
            confirmDismiss: (_) => ConfirmationDialog.show(
              context: context,
              title: context.l10n.deleteQuestionBank,
              message: context.l10n.deleteBookSimple(book.displayName),
              confirmText: context.l10n.delete,
              isDestructive: true,
            ),
            onDismissed: (_) async {
              await widget.bookRepository.deleteBook(book.id);
              await widget.packageService.deletePackage(book.contentHash);
              _loadData();
            },
            child: _buildBookCard(book, progress),
          );
        }),
      ],
    );
  }

  Widget _buildBookCard(Book book, BookProgressSummary? progress) {
    final theme = Theme.of(context);
    final answered = progress?.answeredCount ?? 0;
    final total = book.totalQuestions;
    final progressRatio = total > 0 ? (answered / total).clamp(0.0, 1.0) : 0.0;
    final mutedStyle = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final lastAnsweredAt = progress?.lastAnsweredAt ?? 0;
    final meta = [
      context.l10n.chapterCount(book.totalNodes),
      context.l10n.questionCount(total),
      if (lastAnsweredAt > 0) context.relativeTime(lastAnsweredAt),
    ].join(' · ');

    return AppCard(
      key: AppKeys.bookCard(book.id),
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      padding: EdgeInsets.zero,
      onTap: () => _startPractice(book),
      onLongPress: () => _showBookActionsSheet(book),
      child: Stack(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Leaves room for the overflow button without letting its
                // touch target inflate a single-line title.
                Padding(
                  padding: const EdgeInsets.only(right: 28),
                  child: Text(
                    book.displayName,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      height: 1.3,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  meta,
                  style: mutedStyle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(
                    value: progressRatio,
                    minHeight: 6,
                    backgroundColor: theme.colorScheme.surfaceContainerHighest,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      theme.colorScheme.primary,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  answered > 0
                      ? context.l10n.answeredAccuracy(
                          answered,
                          total,
                          progress!.accuracy,
                        )
                      : context.l10n.notStarted,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          // Fully inside the stack so the whole 48 dp target is hit-testable.
          Positioned(
            top: 4,
            right: 4,
            child: IconButton(
              key: AppKeys.bookQuickActions(book.id),
              icon: const Icon(AppIcons.more, size: AppIconSize.list),
              color: theme.colorScheme.onSurfaceVariant,
              tooltip: context.l10n.quickActions,
              onPressed: () => _showBookActionsSheet(book),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildImportOverlay() {
    return Container(
      color: Colors.black.withValues(alpha: 0.5),
      child: Center(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 40),
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                context.l10n.importingPackage,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 17,
                ),
              ),
              const SizedBox(height: 16),
              if (_importProgress != null)
                LinearProgressIndicator(value: _importProgress)
              else
                const LinearProgressIndicator(),
              const SizedBox(height: 12),
              Text(
                _importStatus,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: 13,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
