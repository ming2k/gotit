import 'package:flutter/material.dart';
import '../../../core/constants/app_keys.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/models/book.dart';
import '../../../data/models/collection.dart';
import '../../../data/models/node.dart';
import '../../../data/models/srs_state.dart';
import '../../../data/models/study_session.dart';
import '../../../data/models/user_answer.dart';
import '../../../data/repositories/book_repository.dart';
import '../../../data/repositories/chat_repository.dart';
import '../../../data/repositories/collection_repository.dart';
import '../../../data/repositories/node_repository.dart';
import '../../../data/repositories/srs_repository.dart';
import '../../../data/repositories/study_session_repository.dart';
import '../../../data/repositories/user_answer_repository.dart';
import '../../common/confirmation_dialog.dart';
import '../../common/metric_card.dart';
import '../../common/mnemora_card.dart';
import '../practice/practice_screen.dart';
import '../test/test_screen.dart';

class BookDetailScreen extends StatefulWidget {
  final int bookId;
  final VoidCallback? onUpdated;

  const BookDetailScreen({
    super.key,
    required this.bookId,
    this.onUpdated,
  });

  @override
  State<BookDetailScreen> createState() => _BookDetailScreenState();
}

class _BookDetailScreenState extends State<BookDetailScreen> {
  final BookRepository _bookRepo = BookRepository();
  final NodeRepository _nodeRepo = NodeRepository();
  final CollectionRepository _collectionRepo = CollectionRepository();
  final StudySessionRepository _sessionRepo = StudySessionRepository();
  final SrsRepository _srsRepo = SrsRepository();
  final UserAnswerRepository _answerRepo = UserAnswerRepository();
  final ChatRepository _chatRepo = ChatRepository();

  Book? _book;
  List<Node> _nodes = [];
  List<Collection> _collections = [];
  List<StudySession> _sessions = [];
  SrsStats _srsStats = const SrsStats();
  Map<int, UserAnswer> _answers = {};
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final book = await _bookRepo.getBookById(widget.bookId);
    if (book == null) {
      if (mounted) Navigator.of(context).pop();
      return;
    }

    final nodes = await _nodeRepo.getNodes(widget.bookId);
    final collections = await _collectionRepo.getCollectionsByBook(widget.bookId);
    final sessions = await _sessionRepo.getSessionsByBook(widget.bookId);
    final stats = await _srsRepo.getSrsStats(widget.bookId);
    final answers = await _answerRepo.getUserAnswers(widget.bookId);

    if (!mounted) return;
    setState(() {
      _book = book;
      _nodes = nodes;
      _collections = collections;
      _sessions = sessions;
      _srsStats = stats;
      _answers = answers;
      _isLoading = false;
    });
  }

  Future<void> _createCollection() async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New Collection'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'Collection name',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text.trim()),
            child: const Text('Create'),
          ),
        ],
      ),
    );

    if (name != null && name.isNotEmpty) {
      final now = DateTime.now().millisecondsSinceEpoch;
      await _collectionRepo.insertCollection(
        Collection(
          bookId: widget.bookId,
          name: name,
          createdAt: now,
        ),
      );
      _loadData();
    }
  }

  Future<void> _clearRecords() async {
    final confirmed = await ConfirmationDialog.show(
      context: context,
      title: 'Clear Study Records',
      message: 'Are you sure you want to clear all answer records and sessions for this book? This cannot be undone.',
      confirmText: 'Clear',
      isDestructive: true,
    );

    if (confirmed) {
      await _answerRepo.clearBookProgress(widget.bookId);
      await _sessionRepo.clearBookSessions(widget.bookId);
      await _srsRepo.clearBookSrs(widget.bookId);
      await _chatRepo.clearBookChats(widget.bookId);
      _loadData();
      widget.onUpdated?.call();
    }
  }

  Future<void> _deleteBook() async {
    final confirmed = await ConfirmationDialog.show(
      context: context,
      title: 'Delete Question Bank',
      message: 'Are you sure you want to delete "${_book?.displayName}"? All data will be permanently deleted.',
      confirmText: 'Delete',
      isDestructive: true,
    );

    if (confirmed) {
      await _bookRepo.deleteBook(widget.bookId);
      widget.onUpdated?.call();
      if (mounted) Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (_isLoading || _book == null) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    final book = _book!;
    final totalQuestions = book.totalQuestions;
    final answeredCount = _answers.length;
    final correctCount = _answers.values.where((a) => a.isCorrect == true).length;
    final wrongCount = _answers.values.where((a) => a.isCorrect == false).length;
    final markedCount = _answers.values.where((a) => a.isMarked).length;
    final accuracy = answeredCount > 0 ? (correctCount / answeredCount * 100).round() : 0;

    return Scaffold(
      appBar: AppBar(
        title: Text(book.displayName),
        actions: [
          PopupMenuButton<String>(
            key: AppKeys.bookDetailMoreMenu,
            onSelected: (val) {
              if (val == 'clear') _clearRecords();
              if (val == 'delete') _deleteBook();
            },
            itemBuilder: (ctx) => [
              const PopupMenuItem(
                value: 'clear',
                child: Text('Clear Records'),
              ),
              const PopupMenuItem(
                value: 'delete',
                child: Text('Delete Book', style: TextStyle(color: AppColors.errorColor)),
              ),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(top: 8, bottom: 40),
        children: [
          // Header
          MnemoraCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  book.displayName,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (book.description != null && book.description!.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    book.description!,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                Text(
                  'Total $totalQuestions Questions • ${book.totalNodes} Chapters',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),

          // Primary Actions
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                Expanded(
                  flex: 2,
                  child: FilledButton.icon(
                    key: AppKeys.bookDetailPracticeButton,
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: () {
                      Navigator.of(context, rootNavigator: true).push(
                        MaterialPageRoute(
                          builder: (_) => PracticeScreen(bookId: book.id, mode: 'Practice'),
                        ),
                      ).then((_) => _loadData());
                    },
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: const Text('Practice'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    key: AppKeys.bookDetailTestButton,
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: () {
                      Navigator.of(context, rootNavigator: true).push(
                        MaterialPageRoute(
                          builder: (_) => TestScreen(bookId: book.id),
                        ),
                      ).then((_) => _loadData());
                    },
                    icon: const Icon(Icons.timer_rounded, size: 18),
                    label: const Text('Test'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    key: AppKeys.bookDetailPreviewButton,
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: () {
                      Navigator.of(context, rootNavigator: true).push(
                        MaterialPageRoute(
                          builder: (_) => PracticeScreen(bookId: book.id, mode: 'Preview'),
                        ),
                      ).then((_) => _loadData());
                    },
                    icon: const Icon(Icons.visibility_rounded, size: 18),
                    label: const Text('Preview'),
                  ),
                ),
              ],
            ),
          ),

          // Active session resume banner
          if (_sessions.any((s) => s.isActive)) ...[
            Builder(builder: (context) {
              final active = _sessions.firstWhere((s) => s.isActive);
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Card(
                  color: theme.colorScheme.primaryContainer.withValues(alpha: 0.5),
                  child: ListTile(
                    leading: const Icon(Icons.history_toggle_off_rounded),
                    title: Text('Continue ${active.mode} Session'),
                    subtitle: Text('Progress: ${active.currentIndex + 1}/${active.totalQuestions}'),
                    trailing: FilledButton.tonal(
                      key: AppKeys.bookDetailResumeButton,
                      onPressed: () {
                        Navigator.of(context, rootNavigator: true).push(
                          MaterialPageRoute(
                            builder: (_) => PracticeScreen(
                              bookId: book.id,
                              mode: active.mode,
                            ),
                          ),
                        ).then((_) => _loadData());
                      },
                      child: const Text('Resume'),
                    ),
                  ),
                ),
              );
            }),
          ],

          // Learning Stats Section
          Padding(
            padding: const EdgeInsets.only(left: 20, right: 20, top: 16, bottom: 8),
            child: Text(
              'Learning Overview',
              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
              childAspectRatio: 1.4,
              children: [
                MetricCard(label: 'Answered', value: '$answeredCount'),
                MetricCard(label: 'Accuracy', value: '$accuracy%', valueColor: AppColors.seedColor),
                MetricCard(label: 'Marked', value: '$markedCount', valueColor: AppColors.warningColor),
                MetricCard(label: 'Correct', value: '$correctCount', valueColor: AppColors.successColor),
                MetricCard(label: 'Wrong', value: '$wrongCount', valueColor: AppColors.errorColor),
                MetricCard(label: 'Due Today', value: '${_srsStats.dueToday}'),
              ],
            ),
          ),

          // Collections Section
          Padding(
            padding: const EdgeInsets.only(left: 20, right: 20, top: 20, bottom: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Collections',
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                ),
                IconButton(
                  icon: const Icon(Icons.add_rounded, size: 22),
                  onPressed: _createCollection,
                ),
              ],
            ),
          ),
          if (_collections.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _collections.map((c) {
                  return ActionChip(
                    avatar: const Icon(Icons.bookmark_outline_rounded, size: 16),
                    label: Text(c.name),
                    onPressed: () {
                      Navigator.of(context, rootNavigator: true).push(
                        MaterialPageRoute(
                          builder: (_) => PracticeScreen(
                            bookId: book.id,
                            collectionId: c.id,
                            mode: 'Practice',
                          ),
                        ),
                      ).then((_) => _loadData());
                    },
                  );
                }).toList(),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
              child: Text(
                'No custom collections yet.',
                style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
              ),
            ),

          // Chapter / Node Tree Section
          Padding(
            padding: const EdgeInsets.only(left: 20, right: 20, top: 20, bottom: 8),
            child: Text(
              'Chapters & Sections',
              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
          ),
          if (_nodes.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              child: Text(
                'No chapters available.',
                style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
              ),
            )
          else
            _buildNodeTree(_nodes),
        ],
      ),
    );
  }

  Widget _buildNodeTree(List<Node> nodes, [int depth = 0, String? parentId]) {
    return Column(
      key: depth == 0
          ? AppKeys.bookDetailChaptersTree
          : (parentId != null ? AppKeys.bookDetailNodeSubtree(parentId) : null),
      children: nodes.map((node) {
        final hasChildren = node.children.isNotEmpty;

        if (hasChildren) {
          return _ChapterNodeExpansionTile(
            key: AppKeys.bookDetailNodeTile(node.id),
            node: node,
            depth: depth,
            bookId: widget.bookId,
            onRefresh: _loadData,
            buildSubtree: _buildNodeTree,
          );
        } else {
          return ListTile(
            key: AppKeys.bookDetailNodeTile(node.id),
            contentPadding: EdgeInsets.only(left: 16.0 + (depth * 16.0), right: 16),
            title: Text(node.displayTitle),
            subtitle: Text('${node.questionCount} questions'),
            trailing: const Icon(Icons.chevron_right_rounded, size: 20),
            onTap: () {
              Navigator.of(context, rootNavigator: true).push(
                MaterialPageRoute(
                  builder: (_) => PracticeScreen(
                    bookId: widget.bookId,
                    nodeId: node.id,
                    mode: 'Practice',
                  ),
                ),
              ).then((_) => _loadData());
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
  final VoidCallback onRefresh;
  final Widget Function(List<Node> nodes, int depth, String? parentId) buildSubtree;

  const _ChapterNodeExpansionTile({
    super.key,
    required this.node,
    required this.depth,
    required this.bookId,
    required this.onRefresh,
    required this.buildSubtree,
  });

  @override
  State<_ChapterNodeExpansionTile> createState() => _ChapterNodeExpansionTileState();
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
      tilePadding: EdgeInsets.only(left: 16.0 + (depth * 16.0), right: 16),
      title: Text(
        node.displayTitle,
        style: TextStyle(
          fontWeight: depth == 0 ? FontWeight.bold : FontWeight.w500,
        ),
      ),
      subtitle: Text(
        '${node.questionCount} questions',
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
      trailing: AnimatedRotation(
        turns: _isExpanded ? 0.5 : 0.0,
        duration: const Duration(milliseconds: 200),
        child: Icon(
          key: AppKeys.bookDetailNodeExpandIcon(node.id),
          Icons.expand_more_rounded,
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
      children: [
        if (node.questionCount > 0)
          Padding(
            padding: EdgeInsets.only(
              left: 16.0 + ((depth + 1) * 16.0),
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
                  Navigator.of(context, rootNavigator: true).push(
                    MaterialPageRoute(
                      builder: (_) => PracticeScreen(
                        bookId: widget.bookId,
                        nodeId: node.id,
                        mode: 'Practice',
                      ),
                    ),
                  ).then((_) => widget.onRefresh());
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                  child: Row(
                    children: [
                      Icon(
                        Icons.auto_stories_rounded,
                        size: 18,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Practice All Chapter Questions',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '${node.questionCount} Qs',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.primary,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Icon(
                        Icons.arrow_forward_rounded,
                        size: 16,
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
