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
import '../../../data/models/study_session.dart';
import '../../../data/repositories/book_repository.dart';
import '../../../data/repositories/chat_repository.dart';
import '../../../data/repositories/node_repository.dart';
import '../../../data/repositories/study_session_repository.dart';
import '../../../data/repositories/user_answer_repository.dart';
import '../../../domain/services/package_service.dart';
import '../../../l10n/l10n.dart';
import '../../../platform/app_paths.dart';
import '../../../platform/file_dialog.dart';
import '../../common/confirmation_dialog.dart';
import '../../common/error_state.dart';
import '../../common/metric_card.dart';
import '../../common/app_card.dart';
import '../practice/practice_screen.dart';

class BookDetailScreen extends StatefulWidget {
  final int bookId;
  final VoidCallback? onUpdated;

  const BookDetailScreen({super.key, required this.bookId, this.onUpdated});

  @override
  State<BookDetailScreen> createState() => _BookDetailScreenState();

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties
      ..add(IntProperty('bookId', bookId))
      ..add(ObjectFlagProperty<VoidCallback>.has('onUpdated', onUpdated));
  }
}

class _BookDetailScreenState extends State<BookDetailScreen> {
  late final BookRepository _bookRepo;
  late final NodeRepository _nodeRepo;
  late final StudySessionRepository _sessionRepo;
  late final UserAnswerRepository _answerRepo;
  late final ChatRepository _chatRepo;
  late final PackageService _packageService;

  Book? _book;
  List<Node> _nodes = [];
  StudySession? _activePractice;
  PracticeProgress _progress = PracticeProgress.empty;
  bool _isLoading = true;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    final database = context.read<AppDatabase>();
    final paths = context.read<AppPaths>();
    _bookRepo = BookRepository(database);
    _nodeRepo = NodeRepository(database);
    _sessionRepo = StudySessionRepository(database);
    _answerRepo = UserAnswerRepository(database);
    _chatRepo = ChatRepository(database);
    _packageService = PackageService(
      paths: paths,
      database: database,
      fileDialog: context.read<FileDialogPort>(),
    );
    _loadData();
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

      final (nodes, active, progress) = await (
        _nodeRepo.getNodes(widget.bookId),
        _sessionRepo.getLatestActivePractice([widget.bookId]),
        _answerRepo.getProgressSummaries([widget.bookId]),
      ).wait;

      if (!mounted) return;
      setState(() {
        _book = book;
        _nodes = nodes;
        _activePractice = active[widget.bookId];
        _progress = progress[widget.bookId] ?? PracticeProgress.empty;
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

  Future<void> _practice({
    PracticeScope scope = const BookScope(),
    String mode = StudySessionRepository.modePractice,
  }) async {
    await PracticeScreen.open(
      context,
      bookId: widget.bookId,
      scope: scope,
      mode: mode,
    );
    if (mounted) _loadData();
  }

  Node? _findNode(List<Node> nodes, String nodeId) {
    for (final node in nodes) {
      if (node.id == nodeId) return node;
      final match = _findNode(node.children, nodeId);
      if (match != null) return match;
    }
    return null;
  }

  String _scopeLabel(PracticeScope scope) => switch (scope) {
    ChapterScope(:final nodeId) =>
      _findNode(_nodes, nodeId)?.displayTitle ?? context.l10n.allQuestions,
    _ => context.l10n.allQuestions,
  };

  Future<void> _resetAnswers() async {
    final confirmed = await ConfirmationDialog.show(
      context: context,
      title: context.l10n.resetAllQuestionsTitle,
      message: context.l10n.resetAllQuestionsMessage(_book!.displayName),
      confirmText: context.l10n.reset,
      isDestructive: true,
    );
    if (!confirmed || !mounted) return;
    await _answerRepo.clearBookProgress(widget.bookId);
    if (!mounted) return;
    setState(() => _progress = PracticeProgress.empty);
    widget.onUpdated?.call();
  }

  Future<void> _clearRecords() async {
    final confirmed = await ConfirmationDialog.show(
      context: context,
      title: context.l10n.clearStudyRecords,
      message: context.l10n.clearRecordsMessage,
      confirmText: context.l10n.clear,
      isDestructive: true,
    );

    if (confirmed) {
      await _answerRepo.clearBookProgress(widget.bookId);
      await _sessionRepo.clearBookSessions(widget.bookId);
      await _chatRepo.clearBookChats(widget.bookId);
      _loadData();
      widget.onUpdated?.call();
    }
  }

  Future<void> _deleteBook() async {
    final confirmed = await ConfirmationDialog.show(
      context: context,
      title: context.l10n.deleteQuestionBank,
      message: context.l10n.deleteBookAllData(_book?.displayName ?? ''),
      confirmText: context.l10n.delete,
      isDestructive: true,
    );

    if (confirmed) {
      final contentHash = _book?.contentHash ?? '';
      await _bookRepo.deleteBook(widget.bookId);
      await _packageService.deletePackage(contentHash);
      widget.onUpdated?.call();
      if (mounted) Navigator.of(context).pop();
    }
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
    final totalQuestions = book.totalQuestions;

    return Scaffold(
      appBar: AppBar(
        title: Text(book.displayName),
        actions: [
          PopupMenuButton<String>(
            key: AppKeys.bookDetailMoreMenu,
            icon: const Icon(AppIcons.more),
            onSelected: (val) {
              if (val == 'reset') _resetAnswers();
              if (val == 'clear') _clearRecords();
              if (val == 'delete') _deleteBook();
            },
            itemBuilder: (ctx) => [
              PopupMenuItem(
                key: AppKeys.bookDetailResetAnswers,
                value: 'reset',
                enabled: _progress.studiedCount > 0,
                child: Text(context.l10n.resetAllQuestions),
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
                  context.l10n.deleteBook,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(top: 8, bottom: 40),
        children: [
          // Header
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  book.displayName,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (book.description != null &&
                    book.description!.isNotEmpty) ...[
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
                  context.l10n.questionsChaptersInline(
                    totalQuestions,
                    book.totalNodes,
                  ),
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
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: () => _practice(),
                    icon: const Icon(AppIcons.start),
                    label: Text(context.l10n.practice),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    key: AppKeys.bookDetailPreviewButton,
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: () =>
                        _practice(mode: StudySessionRepository.modePreview),
                    icon: const Icon(
                      AppIcons.preview,
                      size: AppIconSize.inline,
                    ),
                    label: Text(context.l10n.preview),
                  ),
                ),
              ],
            ),
          ),

          // Most recent practice position, in its own scope
          if (_activePractice case final active?)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Card(
                color: theme.colorScheme.primaryContainer.withValues(
                  alpha: 0.5,
                ),
                child: ListTile(
                  leading: const Icon(AppIcons.history),
                  title: Text(context.l10n.continuePractice),
                  subtitle: Text(
                    '${_scopeLabel(active.scope)}\n'
                    '${context.l10n.questionOf(active.currentIndex + 1, active.totalQuestions)}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: FilledButton.tonal(
                    key: AppKeys.bookDetailResumeButton,
                    onPressed: () => _practice(scope: active.scope),
                    child: Text(context.l10n.resume),
                  ),
                ),
              ),
            ),

          // Learning Stats Section
          _SectionHeader(title: context.l10n.learningOverview),
          _buildProgress(totalQuestions),

          // Chapter / Node Tree Section
          _SectionHeader(title: context.l10n.chaptersSections),
          if (_nodes.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              child: Text(
                context.l10n.noChapters,
                style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
              ),
            )
          else
            _buildNodeTree(_nodes),
        ],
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
            contentPadding: EdgeInsets.only(
              left: 16.0 + (depth * 16.0),
              right: 16,
            ),
            title: Text(node.displayTitle),
            subtitle: Text(context.l10n.questionCount(node.questionCount)),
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
  final VoidCallback onRefresh;
  final Widget Function(List<Node> nodes, int depth, String? parentId)
  buildSubtree;

  const _ChapterNodeExpansionTile({
    super.key,
    required this.node,
    required this.depth,
    required this.bookId,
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
      tilePadding: EdgeInsets.only(left: 16.0 + (depth * 16.0), right: 16),
      title: Text(
        node.displayTitle,
        style: TextStyle(
          fontWeight: depth == 0 ? FontWeight.bold : FontWeight.w500,
        ),
      ),
      subtitle: Text(
        context.l10n.questionCount(node.questionCount),
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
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
