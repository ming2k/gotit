import 'package:flutter/material.dart';
import '../../../data/models/book.dart';
import '../../../data/models/study_session.dart';
import '../../../data/repositories/book_repository.dart';
import '../../../data/repositories/study_session_repository.dart';
import '../../../domain/services/package_service.dart';
import '../../common/book_avatar.dart';
import '../../common/confirmation_dialog.dart';
import '../../common/empty_state.dart';
import '../../common/mnemora_card.dart';
import '../book_detail/book_detail_screen.dart';
import '../practice/practice_screen.dart';
import '../test/test_screen.dart';

class HomeScreen extends StatefulWidget {
  final BookRepository bookRepository;
  final StudySessionRepository sessionRepository;
  final PackageService packageService;

  const HomeScreen({
    super.key,
    required this.bookRepository,
    required this.sessionRepository,
    required this.packageService,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<Book> _books = [];
  Map<int, Map<String, StudySession>> _activeSessions = {};
  bool _isLoading = true;
  String _searchQuery = '';
  bool _isSearchActive = false;
  final TextEditingController _searchController = TextEditingController();

  // Import state
  bool _isImporting = false;
  String _importStatus = '';
  double? _importProgress;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final books = await widget.bookRepository.getBooks(query: _searchQuery);
    final sessions = await widget.sessionRepository.getActiveSessionsPerMode(
      books.map((b) => b.id).toList(),
    );

    if (!mounted) return;
    setState(() {
      _books = books;
      _activeSessions = sessions;
      _isLoading = false;
    });
  }

  Future<void> _importPackage() async {
    setState(() {
      _isImporting = true;
      _importStatus = 'Selecting file...';
      _importProgress = null;
    });

    final result = await widget.packageService.pickAndImport(
      onProgress: (status, progress) {
        if (mounted) {
          setState(() {
            _importStatus = status;
            _importProgress = progress;
          });
        }
      },
    );

    if (!mounted) return;
    setState(() => _isImporting = false);

    if (result.isSuccess) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Imported "${result.packageName}" successfully')),
      );
      _loadData();
    } else if (!result.isCancelled) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Import failed: ${result.errorMessage}')),
      );
    }
  }

  Future<void> _deleteBook(Book book) async {
    final confirmed = await ConfirmationDialog.show(
      context: context,
      title: 'Delete Question Bank',
      message: 'Are you sure you want to delete "${book.displayName}"? All progress will be lost.',
      confirmText: 'Delete',
      isDestructive: true,
    );

    if (confirmed) {
      await widget.bookRepository.deleteBook(book.id);
      _loadData();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: _isSearchActive
            ? TextField(
                controller: _searchController,
                autofocus: true,
                decoration: InputDecoration(
                  hintText: 'Search books...',
                  border: InputBorder.none,
                  suffixIcon: IconButton(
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
            : const Text('Library'),
        actions: [
          if (!_isSearchActive)
            IconButton(
              icon: const Icon(Icons.search_rounded),
              onPressed: () {
                setState(() => _isSearchActive = true);
              },
            )
          else
            IconButton(
              icon: const Icon(Icons.close_rounded),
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
            icon: const Icon(Icons.file_upload_outlined),
            tooltip: 'Import Package',
            onPressed: _importPackage,
          ),
        ],
      ),
      body: Stack(
        children: [
          RefreshIndicator(
            onRefresh: _loadData,
            child: _buildBody(),
          ),
          if (_isImporting) _buildImportOverlay(),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading && _books.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_books.isEmpty) {
      if (_searchQuery.isNotEmpty) {
        return EmptyState(
          icon: Icons.search_off_rounded,
          title: 'No results for "$_searchQuery"',
          message: 'Try a different search keyword.',
        );
      }
      return EmptyState(
        icon: Icons.menu_book_rounded,
        title: 'No question banks yet',
        message: 'Import a .mnq or .zip study package to get started.',
        action: FilledButton.icon(
          onPressed: _importPackage,
          icon: const Icon(Icons.file_upload_outlined),
          label: const Text('Import Package'),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.only(top: 8, bottom: 24),
      itemCount: _books.length,
      itemBuilder: (context, index) {
        final book = _books[index];
        final practiceSession = _activeSessions[book.id]?['Practice'];

        return Dismissible(
          key: ValueKey(book.id),
          direction: DismissDirection.endToStart,
          background: Container(
            color: Theme.of(context).colorScheme.error,
            alignment: Alignment.centerRight,
            padding: const EdgeInsets.only(right: 24),
            child: const Icon(Icons.delete_outline_rounded, color: Colors.white, size: 28),
          ),
          confirmDismiss: (_) => ConfirmationDialog.show(
            context: context,
            title: 'Delete Question Bank',
            message: 'Are you sure you want to delete "${book.displayName}"?',
            confirmText: 'Delete',
            isDestructive: true,
          ),
          onDismissed: (_) {
            widget.bookRepository.deleteBook(book.id);
          },
          child: _buildBookCard(book, practiceSession),
        );
      },
    );
  }

  Widget _buildBookCard(Book book, StudySession? practiceSession) {
    final theme = Theme.of(context);
    final hasActiveSession =
        practiceSession != null && practiceSession.totalQuestions > 0;

    return MnemoraCard(
      onLongPress: () => _deleteBook(book),
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => BookDetailScreen(
              bookId: book.id,
              onUpdated: _loadData,
            ),
          ),
        ).then((_) => _loadData());
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              BookAvatar(
                bookId: book.id,
                displayName: book.displayName,
                iconName: book.icon,
                size: 48,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      book.displayName,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${book.totalQuestions} questions',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: Colors.grey),
            ],
          ),
          const SizedBox(height: 14),
          // Practice / Resume Primary Button
          FilledButton.tonal(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(42),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => PracticeScreen(
                    bookId: book.id,
                    mode: 'Practice',
                  ),
                ),
              ).then((_) => _loadData());
            },
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  hasActiveSession ? Icons.play_arrow_rounded : Icons.edit_note_rounded,
                  size: 20,
                ),
                const SizedBox(width: 6),
                Text(hasActiveSession ? 'Resume' : 'Practice'),
                if (hasActiveSession) ...[
                  const Spacer(),
                  Text(
                    '${practiceSession.currentIndex + 1}/${practiceSession.totalQuestions}',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 8),
          // Test & Preview Secondary Buttons
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => TestScreen(bookId: book.id),
                      ),
                    ).then((_) => _loadData());
                  },
                  icon: const Icon(Icons.timer_outlined, size: 16),
                  label: const Text('Test'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => PracticeScreen(
                          bookId: book.id,
                          mode: 'Preview',
                        ),
                      ),
                    ).then((_) => _loadData());
                  },
                  icon: const Icon(Icons.visibility_outlined, size: 16),
                  label: const Text('Preview'),
                ),
              ),
            ],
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
              const Text(
                'Importing Package',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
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
