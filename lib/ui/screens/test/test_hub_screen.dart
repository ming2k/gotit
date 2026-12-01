import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_keys.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/database/app_database.dart';
import '../../../data/models/book.dart';
import '../../../data/models/node.dart';
import '../../../data/models/study_session.dart';
import '../../../data/models/test_snapshot.dart';
import '../../../data/repositories/book_repository.dart';
import '../../../data/repositories/node_repository.dart';
import '../../../data/repositories/settings_repository.dart';
import '../../../data/repositories/study_session_repository.dart';
import '../../../l10n/l10n.dart';
import '../../common/confirmation_dialog.dart';
import '../../common/empty_state.dart';
import '../../common/error_state.dart';
import '../../common/mnemora_card.dart';
import 'test_result_view.dart';
import 'test_screen.dart';

/// Dedicated test hub: configure and launch a simulated exam, and inspect
/// completed test history across all books (ADR-0018).
class TestHubScreen extends StatefulWidget {
  final BookRepository bookRepository;
  final StudySessionRepository sessionRepository;
  final NodeRepository? nodeRepository;
  final Listenable? refreshSignal;

  const TestHubScreen({
    super.key,
    required this.bookRepository,
    required this.sessionRepository,
    this.nodeRepository,
    this.refreshSignal,
  });

  @override
  State<TestHubScreen> createState() => _TestHubScreenState();
}

class _TestHubScreenState extends State<TestHubScreen> {
  static const List<int> _questionCounts = [10, 20, 50, 100];

  late final NodeRepository _nodeRepository;

  List<Book> _books = const [];
  Map<int, Book> _bookMap = const {};
  int? _selectedBookId;
  List<(Node, int)> _flatNodes = const [];
  String? _selectedNodeId;
  List<StudySession> _history = const [];

  bool _isLoading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _nodeRepository =
        widget.nodeRepository ?? NodeRepository(context.read<AppDatabase>());
    widget.refreshSignal?.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    widget.refreshSignal?.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    if (_failed) {
      setState(() {
        _isLoading = true;
        _failed = false;
      });
    }
    try {
      final results = await Future.wait<Object>([
        widget.bookRepository.getBooks(),
        widget.sessionRepository.getAllCompletedTests(),
      ]);
      final books = results[0] as List<Book>;
      final history = results[1] as List<StudySession>;
      final bookMap = {for (final b in books) b.id: b};

      int? nextBookId = _selectedBookId;
      if (nextBookId == null || !bookMap.containsKey(nextBookId)) {
        nextBookId = books.isNotEmpty ? books.first.id : null;
      }

      List<(Node, int)> flatNodes = const [];
      String? nextNodeId = _selectedNodeId;
      if (nextBookId != null) {
        final tree = await _nodeRepository.getNodes(nextBookId);
        flatNodes = _flattenNodes(tree);
        if (nextNodeId != null &&
            !flatNodes.any((entry) => entry.$1.id == nextNodeId)) {
          nextNodeId = null;
        }
      } else {
        nextNodeId = null;
      }

      if (!mounted) return;
      setState(() {
        _books = books;
        _bookMap = bookMap;
        _selectedBookId = nextBookId;
        _flatNodes = flatNodes;
        _selectedNodeId = nextNodeId;
        _history = history;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _failed = true;
      });
    }
  }

  Future<void> _onBookChanged(int? bookId) async {
    if (bookId == null || bookId == _selectedBookId) return;
    final tree = await _nodeRepository.getNodes(bookId);
    if (!mounted) return;
    setState(() {
      _selectedBookId = bookId;
      _flatNodes = _flattenNodes(tree);
      _selectedNodeId = null;
    });
  }

  List<(Node, int)> _flattenNodes(List<Node> nodes, [int depth = 0]) {
    final result = <(Node, int)>[];
    for (final node in nodes) {
      result.add((node, depth));
      if (node.children.isNotEmpty) {
        result.addAll(_flattenNodes(node.children, depth + 1));
      }
    }
    return result;
  }

  Future<void> _startTest(int questionCount) async {
    final bookId = _selectedBookId;
    if (bookId == null) return;
    await TestScreen.open(
      context,
      bookId: bookId,
      nodeId: _selectedNodeId,
      questionCount: questionCount,
    );
    if (mounted) _load();
  }

  Future<void> _deleteHistoryItem(StudySession session) async {
    final confirmed = await ConfirmationDialog.show(
      context: context,
      title: context.l10n.deleteTestRecord,
      message: context.l10n.deleteTestRecordMessage,
      confirmText: context.l10n.delete,
      isDestructive: true,
    );
    if (!confirmed) return;
    await widget.sessionRepository.deleteSession(session.id);
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.l10n.navTest)),
      body: _failed
          ? ErrorState(onRetry: _load)
          : _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(onRefresh: _load, child: _buildBody(context)),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_books.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          SizedBox(
            height: 420,
            child: EmptyState(
              icon: Icons.quiz_outlined,
              title: context.l10n.noBanksForTest,
              message: context.l10n.noBanksForTestMessage,
            ),
          ),
        ],
      );
    }

    final theme = Theme.of(context);
    final settings = context.watch<SettingsRepository>();
    final selectedCount = settings.testQuestionCount;

    return ListView(
      padding: const EdgeInsets.only(top: 8, bottom: 28),
      children: [
        // ── Test Composer ────────────────────────────────────────────────
        MnemoraCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                context.l10n.newTest,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<int>(
                key: AppKeys.testHubBookPicker,
                initialValue: _selectedBookId,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: context.l10n.questionBank,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 12,
                  ),
                ),
                items: [
                  for (final book in _books)
                    DropdownMenuItem<int>(
                      value: book.id,
                      child: Text(
                        book.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: _onBookChanged,
              ),
              if (_flatNodes.isNotEmpty) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<String?>(
                  key: AppKeys.testHubScopePicker,
                  initialValue: _selectedNodeId,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: context.l10n.testScope,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                  ),
                  items: [
                    DropdownMenuItem<String?>(
                      value: null,
                      child: Text(context.l10n.wholeBook),
                    ),
                    for (final (node, depth) in _flatNodes)
                      DropdownMenuItem<String?>(
                        value: node.id,
                        child: Text(
                          '${'  ' * depth}${node.displayTitle}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (value) {
                    setState(() => _selectedNodeId = value);
                  },
                ),
              ],
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    context.l10n.testQuestionCount,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  Text(
                    context.l10n.items(selectedCount),
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  for (final count in _questionCounts)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: InkWell(
                          key: AppKeys.questionCountButton(count),
                          onTap: () => settings.setTestQuestionCount(count),
                          borderRadius: BorderRadius.circular(10),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 160),
                            padding: const EdgeInsets.symmetric(vertical: 9),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: selectedCount == count
                                  ? theme.colorScheme.primaryContainer
                                  : theme.colorScheme.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: selectedCount == count
                                    ? theme.colorScheme.primary
                                    : theme.colorScheme.outlineVariant
                                          .withValues(alpha: 0.5),
                                width: selectedCount == count ? 1.5 : 0.8,
                              ),
                            ),
                            child: Text(
                              '$count',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: selectedCount == count
                                    ? FontWeight.bold
                                    : FontWeight.w500,
                                color: selectedCount == count
                                    ? theme.colorScheme.onPrimaryContainer
                                    : theme.colorScheme.onSurface,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                key: AppKeys.testHubStartButton,
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: () => _startTest(selectedCount),
                icon: const Icon(Icons.timer_rounded, size: 19),
                label: Text(context.l10n.startTest),
              ),
            ],
          ),
        ),

        // ── Test History ─────────────────────────────────────────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
          child: Text(
            context.l10n.testHistory,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        if (_history.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            child: Column(
              children: [
                Icon(
                  Icons.history_rounded,
                  size: 36,
                  color: theme.colorScheme.outline,
                ),
                const SizedBox(height: 8),
                Text(
                  context.l10n.noTestsYet,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  context.l10n.noTestsYetMessage,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          )
        else
          for (final session in _history) _buildHistoryTile(context, session),
      ],
    );
  }

  Widget _buildHistoryTile(BuildContext context, StudySession session) {
    final theme = Theme.of(context);
    final entries = TestSnapshot.decode(session.answersJson);
    final correct = entries.where((e) => e.isCorrect == true).length;
    final total = session.totalQuestions;
    final percent = total > 0 ? (correct / total * 100).round() : 0;
    final color = percent >= 60 ? AppColors.successColor : AppColors.errorColor;
    final bookName = _bookMap[session.bookId]?.displayName ?? '';

    return MnemoraCard(
      key: AppKeys.testHistoryItem(session.id),
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      padding: EdgeInsets.zero,
      onTap: () => TestResultScreen.open(context, sessionId: session.id),
      child: ListTile(
        contentPadding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
        leading: Container(
          width: 52,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(vertical: 6),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            '$percent%',
            style: theme.textTheme.labelLarge?.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        title: Text(
          bookName.isNotEmpty
              ? bookName
              : context.dateTime(session.lastActiveTime),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        subtitle: Text(
          '${context.l10n.testHistorySummary(correct, total, Formatters.formatSeconds(session.elapsedSeconds))}\n'
          '${context.dateTime(session.lastActiveTime)}',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        isThreeLine: true,
        trailing: IconButton(
          key: AppKeys.testHistoryDeleteButton(session.id),
          icon: Icon(
            Icons.delete_outline_rounded,
            size: 20,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          tooltip: context.l10n.delete,
          onPressed: () => _deleteHistoryItem(session),
        ),
      ),
    );
  }
}
