import 'package:flutter/foundation.dart';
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

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties.add(
      FlagProperty(
        'hasRefreshSignal',
        value: refreshSignal != null,
        ifTrue: 'refreshable',
      ),
    );
  }
}

class _TestHubScreenState extends State<TestHubScreen> {
  static const List<int> _questionCounts = [10, 20, 50, 100];
  static const double _gutter = 16;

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

  Future<bool> _confirmDelete() => ConfirmationDialog.show(
    context: context,
    title: context.l10n.deleteTestRecord,
    message: context.l10n.deleteTestRecordMessage,
    confirmText: context.l10n.delete,
    isDestructive: true,
  );

  Future<void> _deleteSession(StudySession session) async {
    // Drop the row immediately so a dismissed tile leaves the tree this frame.
    setState(() {
      _history = [
        for (final s in _history)
          if (s.id != session.id) s,
      ];
    });
    await widget.sessionRepository.deleteSession(session.id);
    if (mounted) _load();
  }

  Future<void> _openResult(StudySession session) async {
    await TestResultScreen.open(context, sessionId: session.id);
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

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(_gutter),
      children: [
        _buildComposer(context),
        const SizedBox(height: 28),
        _buildHistoryHeader(context),
        const SizedBox(height: 10),
        if (_history.isEmpty)
          _buildHistoryEmpty(context)
        else
          for (final (index, session) in _history.indexed) ...[
            if (index > 0) const SizedBox(height: 8),
            _buildHistoryTile(context, session),
          ],
      ],
    );
  }

  Widget _buildComposer(BuildContext context) {
    final theme = Theme.of(context);
    final settings = context.watch<SettingsRepository>();
    final selectedCount = settings.testQuestionCount;
    final fieldDecoration = InputDecoration(
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    );

    return MnemoraCard(
      margin: EdgeInsets.zero,
      padding: const EdgeInsets.all(_gutter),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            context.l10n.newTest,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<int>(
            key: AppKeys.testHubBookPicker,
            initialValue: _selectedBookId,
            isExpanded: true,
            decoration: fieldDecoration.copyWith(
              labelText: context.l10n.questionBank,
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
            // A form field keeps its own value; re-key per book so switching
            // books resets the scope instead of holding a foreign node id.
            KeyedSubtree(
              key: ValueKey(_selectedBookId),
              child: DropdownButtonFormField<String?>(
                key: AppKeys.testHubScopePicker,
                initialValue: _selectedNodeId,
                isExpanded: true,
                decoration: fieldDecoration.copyWith(
                  labelText: context.l10n.testScope,
                ),
                items: [
                  DropdownMenuItem<String?>(
                    value: null,
                    child: Text(context.l10n.wholeBook),
                  ),
                  for (final (node, depth) in _flatNodes)
                    DropdownMenuItem<String?>(
                      value: node.id,
                      child: Padding(
                        padding: EdgeInsets.only(left: depth * 12.0),
                        child: Text(
                          node.displayTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                ],
                selectedItemBuilder: (context) => [
                  Text(context.l10n.wholeBook),
                  for (final (node, _) in _flatNodes)
                    Text(
                      node.displayTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
                onChanged: (value) => setState(() => _selectedNodeId = value),
              ),
            ),
          ],
          const SizedBox(height: 20),
          Text(
            context.l10n.testQuestionCount,
            style: theme.textTheme.labelLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          SegmentedButton<int>(
            showSelectedIcon: false,
            segments: [
              for (final count in _questionCounts)
                ButtonSegment<int>(
                  value: count,
                  label: Text(
                    '$count',
                    key: AppKeys.questionCountButton(count),
                  ),
                ),
            ],
            selected: {
              _questionCounts.contains(selectedCount)
                  ? selectedCount
                  : _questionCounts.first,
            },
            onSelectionChanged: (selection) =>
                settings.setTestQuestionCount(selection.first),
          ),
          const SizedBox(height: 20),
          FilledButton(
            key: AppKeys.testHubStartButton,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () => _startTest(selectedCount),
            child: Text(context.l10n.startTest),
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryHeader(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              context.l10n.testHistory,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          if (_history.isNotEmpty)
            Text(
              '${_history.length}',
              style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildHistoryEmpty(BuildContext context) {
    final theme = Theme.of(context);
    return MnemoraCard(
      margin: EdgeInsets.zero,
      padding: const EdgeInsets.symmetric(horizontal: _gutter, vertical: 24),
      color: theme.colorScheme.surfaceContainerLow,
      child: Column(
        children: [
          Text(
            context.l10n.noTestsYet,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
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

    return Dismissible(
      key: AppKeys.testHistoryItem(session.id),
      direction: DismissDirection.endToStart,
      confirmDismiss: (_) => _confirmDelete(),
      onDismissed: (_) => _deleteSession(session),
      background: Container(
        alignment: AlignmentDirectional.centerEnd,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        decoration: BoxDecoration(
          color: theme.colorScheme.errorContainer,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(
          context.l10n.delete,
          style: theme.textTheme.labelLarge?.copyWith(
            color: theme.colorScheme.onErrorContainer,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      child: MnemoraCard(
        margin: EdgeInsets.zero,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        onTap: () => _openResult(session),
        onLongPress: () async {
          if (await _confirmDelete()) _deleteSession(session);
        },
        child: Row(
          children: [
            Container(
              width: 56,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '$percent%',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          bookName.isNotEmpty
                              ? bookName
                              : context.l10n.testTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        context.relativeTime(session.lastActiveTime),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    context.l10n.testHistorySummary(
                      correct,
                      total,
                      Formatters.formatSeconds(session.elapsedSeconds),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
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
