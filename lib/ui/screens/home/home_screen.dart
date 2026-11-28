import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/config/app_environment.dart';
import '../../../core/constants/app_keys.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/database/app_database.dart';
import '../../../data/models/book.dart';
import '../../../data/models/study_session.dart';
import '../../../data/repositories/book_repository.dart';
import '../../../data/repositories/srs_repository.dart';
import '../../../data/repositories/study_session_repository.dart';
import '../../../data/repositories/user_answer_repository.dart';
import '../../../domain/services/package_service.dart';
import '../../../l10n/l10n.dart';
import '../../common/confirmation_dialog.dart';
import '../../common/empty_state.dart';
import '../../common/error_state.dart';
import '../../common/mnemora_card.dart';
import '../book_detail/book_detail_screen.dart';
import '../practice/practice_screen.dart';
import '../test/test_screen.dart';

/// The central library hub displaying the user's question banks with
/// clear learning progression, spaced repetition alerts, and an uncluttered
/// bookshelf visual hierarchy.
///
/// Follows ADR-0003:
/// - Eliminates multi-button noise from book cards in favor of progressive disclosure.
/// - Prioritizes in-progress sessions in a dedicated "Continue Learning" Hero section.
/// - Provides secondary actions (Test, Preview, Delete) via clean bottom sheets.
class HomeScreen extends StatefulWidget {
  final BookRepository bookRepository;
  final StudySessionRepository sessionRepository;
  final PackageService packageService;
  final UserAnswerRepository? userAnswerRepository;
  final SrsRepository? srsRepository;
  final DemoSeedPort? demoSeeder;

  const HomeScreen({
    super.key,
    required this.bookRepository,
    required this.sessionRepository,
    required this.packageService,
    this.userAnswerRepository,
    this.srsRepository,
    this.demoSeeder,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final UserAnswerRepository _userAnswerRepository;
  late final SrsRepository _srsRepository;

  List<Book> _books = [];
  Map<int, Map<String, StudySession>> _activeSessions = {};
  StudySession? _recentActiveSession;
  Book? _recentActiveBook;
  Map<int, BookProgressSummary> _progressSummaries = {};
  Map<int, int> _srsDueCounts = {};
  int _totalDueCount = 0;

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
    final needsDatabase =
        widget.userAnswerRepository == null || widget.srsRepository == null;
    final database = needsDatabase ? context.read<AppDatabase>() : null;
    _userAnswerRepository =
        widget.userAnswerRepository ?? UserAnswerRepository(database!);
    _srsRepository = widget.srsRepository ?? SrsRepository(database!);
    _loadData();
  }

  @override
  void dispose() {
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

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final books = await widget.bookRepository.getBooks(query: _searchQuery);

      final bookIds = books.map((b) => b.id).toList();

      final sessions = await widget.sessionRepository.getActiveSessionsPerMode(
        bookIds,
      );
      final allSessions = await widget.sessionRepository.getAllSessions();
      final progressMap = await _userAnswerRepository.getProgressSummaries(
        bookIds,
      );
      final dueMap = await _srsRepository.getDueCountsByBooks(bookIds);

      // Identify the single most recently active in-progress session for the hero
      StudySession? recentSession;
      Book? recentBook;
      for (final s in allSessions) {
        if (s.isActive && s.totalQuestions > 0) {
          final match = books.where((b) => b.id == s.bookId).firstOrNull;
          if (match != null) {
            recentSession = s;
            recentBook = match;
            break;
          }
        }
      }

      int totalDue = 0;
      for (final count in dueMap.values) {
        totalDue += count;
      }

      if (!mounted) return;
      setState(() {
        _books = books;
        _activeSessions = sessions;
        _recentActiveSession = recentSession;
        _recentActiveBook = recentBook;
        _progressSummaries = progressMap;
        _srsDueCounts = dueMap;
        _totalDueCount = totalDue;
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

    final result = await widget.packageService.pickAndImport(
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

    if (result.isSuccess) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.l10n.importedSuccess(result.packageName)),
        ),
      );
      _loadData();
    } else if (result.isDuplicate) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.l10n.alreadyInLibrary(result.packageName)),
        ),
      );
      _loadData();
    } else if (!result.isCancelled) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.l10n.importFailed(result.errorMessage ?? '')),
        ),
      );
    }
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

  void _resumeSession(Book book, StudySession session) {
    if (session.mode == 'Test') {
      Navigator.of(context, rootNavigator: true)
          .push(MaterialPageRoute(builder: (_) => TestScreen(bookId: book.id)))
          .then((_) => _loadData());
    } else {
      Navigator.of(context, rootNavigator: true)
          .push(
            MaterialPageRoute(
              builder: (_) =>
                  PracticeScreen(bookId: book.id, mode: session.mode),
            ),
          )
          .then((_) => _loadData());
    }
  }

  void _startPractice(Book book) {
    Navigator.of(context, rootNavigator: true)
        .push(
          MaterialPageRoute(
            builder: (_) => PracticeScreen(bookId: book.id, mode: 'Practice'),
          ),
        )
        .then((_) => _loadData());
  }

  void _startTest(Book book) {
    Navigator.of(context, rootNavigator: true)
        .push(MaterialPageRoute(builder: (_) => TestScreen(bookId: book.id)))
        .then((_) => _loadData());
  }

  void _startPreview(Book book) {
    Navigator.of(context, rootNavigator: true)
        .push(
          MaterialPageRoute(
            builder: (_) => PracticeScreen(bookId: book.id, mode: 'Preview'),
          ),
        )
        .then((_) => _loadData());
  }

  void _showBookActionsSheet(Book book) {
    final theme = Theme.of(context);
    final practiceSession = _activeSessions[book.id]?['Practice'];
    final hasActivePractice =
        practiceSession != null && practiceSession.totalQuestions > 0;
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
                      hasActivePractice
                          ? Icons.play_arrow_rounded
                          : Icons.edit_note_rounded,
                      color: theme.colorScheme.primary,
                      size: 22,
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
                      : Text(
                          context.l10n.simulatedTestSubtitle,
                          style: TextStyle(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _startPractice(book);
                  },
                ),
                ListTile(
                  key: AppKeys.sheetSimulatedTest,
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.secondaryContainer,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.timer_rounded,
                      color: theme.colorScheme.secondary,
                      size: 22,
                    ),
                  ),
                  title: Text(
                    context.l10n.simulatedTest,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    context.l10n.simulatedTestSubtitle,
                    style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                  ),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _startTest(book);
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
                      Icons.visibility_rounded,
                      color: theme.colorScheme.tertiary,
                      size: 22,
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
                  leading: const Icon(Icons.info_outline_rounded),
                  title: Text(context.l10n.viewDetailsChapters),
                  trailing: const Icon(Icons.chevron_right_rounded, size: 20),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _openBookDetail(book);
                  },
                ),
                ListTile(
                  key: AppKeys.sheetDeleteBook,
                  leading: Icon(
                    Icons.delete_outline_rounded,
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: _isSearchActive
            ? TextField(
                key: AppKeys.homeSearchField,
                controller: _searchController,
                autofocus: true,
                decoration: InputDecoration(
                  hintText: context.l10n.searchBooksHint,
                  border: InputBorder.none,
                  suffixIcon: IconButton(
                    key: AppKeys.homeClearSearchButton,
                    icon: const Icon(Icons.clear_rounded),
                    onPressed: () {
                      _searchController.clear();
                      _searchQuery = '';
                      _loadData();
                    },
                  ),
                ),
                onChanged: (val) {
                  _searchQuery = val;
                  _loadData();
                },
              )
            : Text(
                context.l10n.navLibrary,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
        actions: [
          if (!_isSearchActive)
            IconButton(
              key: AppKeys.homeSearchButton,
              icon: const Icon(Icons.search_rounded),
              tooltip: context.l10n.searchTooltip,
              onPressed: () {
                setState(() => _isSearchActive = true);
              },
            )
          else
            IconButton(
              key: AppKeys.homeCloseSearchButton,
              icon: const Icon(Icons.close_rounded),
              tooltip: context.l10n.closeSearchTooltip,
              onPressed: () {
                setState(() {
                  _isSearchActive = false;
                  _searchController.clear();
                  _searchQuery = '';
                });
                _loadData();
              },
            ),
          IconButton(
            key: AppKeys.homeImportButton,
            icon: const Icon(Icons.file_upload_rounded),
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
          icon: Icons.search_off_rounded,
          title: context.l10n.noResults(_searchQuery),
          message: context.l10n.tryDifferentSearch,
        );
      }
      final supportsDemo = widget.demoSeeder != null;
      return EmptyState(
        icon: Icons.auto_stories_rounded,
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
                icon: const Icon(Icons.download_rounded),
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
                icon: const Icon(Icons.file_upload_rounded),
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
                icon: const Icon(Icons.file_upload_rounded),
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

    final hasHero =
        _recentActiveSession != null &&
        _recentActiveBook != null &&
        _searchQuery.isEmpty;

    return ListView(
      padding: const EdgeInsets.only(top: 8, bottom: 24),
      children: [
        // 1. Hero: In-progress session pick-up card
        if (hasHero) _buildHeroCard(_recentActiveBook!, _recentActiveSession!),

        // 2. Bookshelf Header with counters & SRS status
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
          child: Row(
            children: [
              Text(
                context.l10n.questionBanks,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.2,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${_books.length}',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              const Spacer(),
              if (_totalDueCount > 0)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.warningColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: AppColors.warningColor.withValues(alpha: 0.3),
                      width: 0.8,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.alarm_rounded,
                        size: 13,
                        color: AppColors.warningColor,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        context.l10n.dueCount(_totalDueCount),
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: AppColors.warningColor,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),

        // 3. Bookshelf Items
        ..._books.map((book) {
          final progress = _progressSummaries[book.id];
          final dueCount = _srsDueCounts[book.id] ?? 0;

          return Dismissible(
            key: ValueKey(book.id),
            direction: DismissDirection.endToStart,
            background: Container(
              color: Theme.of(context).colorScheme.error,
              alignment: Alignment.centerRight,
              padding: const EdgeInsets.only(right: 24),
              child: const Icon(
                Icons.delete_outline_rounded,
                color: Colors.white,
                size: 28,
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
            child: _buildCleanBookCard(book, progress, dueCount),
          );
        }),
      ],
    );
  }

  Widget _buildHeroCard(Book book, StudySession session) {
    final theme = Theme.of(context);
    final progressRatio = session.totalQuestions > 0
        ? ((session.currentIndex + 1) / session.totalQuestions).clamp(0.0, 1.0)
        : 0.0;
    final percent = (progressRatio * 100).round();

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
      child: Material(
        key: AppKeys.homeHeroCard,
        color: theme.colorScheme.primaryContainer.withValues(alpha: 0.35),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: theme.colorScheme.primary.withValues(alpha: 0.25),
            width: 1.0,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _openBookDetail(book),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Section eyebrow
                Row(
                  children: [
                    Icon(
                      Icons.play_circle_filled_rounded,
                      size: 15,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      context.l10n.continueLearning,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.6,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surface.withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        context.sessionModeLabel(session.mode),
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Book info
                Column(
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
                    const SizedBox(height: 3),
                    Text(
                      context.l10n.questionOf(
                        session.currentIndex + 1,
                        session.totalQuestions,
                      ),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Progress line
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: progressRatio,
                    minHeight: 5,
                    backgroundColor: theme.colorScheme.surfaceContainerHighest,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      theme.colorScheme.primary,
                    ),
                  ),
                ),
                const SizedBox(height: 12),

                // CTA action row
                Row(
                  children: [
                    Text(
                      context.l10n.percentComplete(percent),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const Spacer(),
                    FilledButton.icon(
                      key: AppKeys.homeHeroResumeButton,
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onPressed: () => _resumeSession(book, session),
                      icon: const Icon(Icons.play_arrow_rounded, size: 18),
                      label: Text(
                        context.l10n.resumeMode(
                          context.sessionModeLabel(session.mode),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCleanBookCard(
    Book book,
    BookProgressSummary? progress,
    int dueCount,
  ) {
    final theme = Theme.of(context);
    final answered = progress?.answeredCount ?? 0;
    final total = book.totalQuestions;
    final progressRatio = total > 0 ? (answered / total).clamp(0.0, 1.0) : 0.0;
    final percent = (progressRatio * 100).round();

    return MnemoraCard(
      key: AppKeys.bookCard(book.id),
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      onTap: () => _openBookDetail(book),
      onLongPress: () => _showBookActionsSheet(book),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Content
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Book Title
                Text(
                  book.displayName,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    height: 1.25,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),

                // Question volume & chapter stats
                Text(
                  context.l10n.questionsChapters(
                    book.totalQuestions,
                    book.totalNodes,
                  ),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),

                // Progression bar (when answered > 0)
                if (answered > 0) ...[
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(
                      value: progressRatio,
                      minHeight: 4,
                      backgroundColor:
                          theme.colorScheme.surfaceContainerHighest,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        theme.colorScheme.primary,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Text(
                        '$answered/$total ($percent%)',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontSize: 11,
                        ),
                      ),
                      if (progress != null && progress.accuracy > 0) ...[
                        Text(
                          context.l10n.correctPercent(progress.accuracy),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: AppColors.successColor,
                            fontWeight: FontWeight.w600,
                            fontSize: 11,
                          ),
                        ),
                      ],
                      if (dueCount > 0) ...[
                        const Spacer(),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.warningColor.withValues(
                              alpha: 0.12,
                            ),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            context.l10n.dueCountShort(dueCount),
                            style: const TextStyle(
                              color: AppColors.warningColor,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ] else if (dueCount > 0) ...[
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.warningColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      context.l10n.dueToday(dueCount),
                      style: const TextStyle(
                        color: AppColors.warningColor,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),

          // 3. Trailing Quick-Action Menu Trigger
          IconButton(
            key: AppKeys.bookQuickActions(book.id),
            icon: const Icon(Icons.more_vert_rounded, size: 20),
            color: theme.colorScheme.onSurfaceVariant,
            tooltip: context.l10n.quickActions,
            onPressed: () => _showBookActionsSheet(book),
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
