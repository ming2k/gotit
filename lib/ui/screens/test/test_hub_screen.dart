import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_keys.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/theme/app_theme.dart';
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
import '../../../domain/services/package_service.dart';
import '../../../platform/app_paths.dart';
import '../../../l10n/l10n.dart';
import '../../common/confirmation_dialog.dart';
import '../../common/empty_state.dart';
import '../../common/error_state.dart';
import '../../common/app_card.dart';
import '../../common/study_controls.dart';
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
  List<({StudySession session, String? chapter})> _drafts = const [];

  bool _isLoading = true;
  bool _failed = false;
  int _loadGeneration = 0;
  bool _examOpen = false;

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
    final generation = ++_loadGeneration;
    if (_failed) {
      setState(() {
        _isLoading = true;
        _failed = false;
      });
    }
    try {
      final (books, history, drafts) = await (
        widget.bookRepository.getBooks(),
        widget.sessionRepository.getAllCompletedTests(),
        widget.sessionRepository.getActiveTests(),
      ).wait;
      final bookMap = {for (final b in books) b.id: b};

      int? nextBookId = _selectedBookId;
      if (nextBookId == null || !bookMap.containsKey(nextBookId)) {
        nextBookId = books.isNotEmpty ? books.first.id : null;
      }

      List<(Node, int)> flatNodes = const [];
      String? nextNodeId = nextBookId == _selectedBookId
          ? _selectedNodeId
          : null;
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

      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _books = books;
        _bookMap = bookMap;
        _selectedBookId = nextBookId;
        _flatNodes = flatNodes;
        _selectedNodeId = nextNodeId;
        _history = history;
        _drafts = drafts;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _isLoading = false;
        _failed = true;
      });
    }
  }

  Future<void> _onBookChanged(int bookId) async {
    if (bookId == _selectedBookId) return;
    final generation = ++_loadGeneration;
    try {
      final tree = await _nodeRepository.getNodes(bookId);
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _selectedBookId = bookId;
        _flatNodes = _flattenNodes(tree);
        _selectedNodeId = null;
      });
    } catch (_) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() => _failed = true);
    }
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

  Future<void> _openTest({int? count, StudySession? draft}) async {
    final bookId = draft?.bookId ?? _selectedBookId;
    if (_examOpen || bookId == null) return;
    // Prevent a double tap from opening two editors for the same snapshot.
    _examOpen = true;
    try {
      await TestScreen.open(
        context,
        bookId: bookId,
        nodeId: draft == null ? _selectedNodeId : draft.nodeId,
        questionCount: count,
        resumeSessionId: draft?.id,
      );
      if (mounted) await _load();
    } finally {
      _examOpen = false;
    }
  }

  Future<void> _discardTest(StudySession session) async {
    final l10n = context.l10n;
    final confirmed = await ConfirmationDialog.show(
      context: context,
      title: l10n.discardTest,
      message: l10n.discardTestMessage,
      confirmText: l10n.discardTest,
      isDestructive: true,
    );
    if (!confirmed || !mounted) return;
    try {
      await widget.sessionRepository.discardActiveTest(session.id);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(l10n.discardTestFailed)));
    }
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
    final packages = PackageService(
      paths: context.read<AppPaths>(),
      database: context.read<AppDatabase>(),
    );
    await widget.sessionRepository.deleteSession(session.id);
    await packages.deletePackage(session.testPackageHash ?? '');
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
    if (_books.isEmpty && _history.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          SizedBox(
            height: 420,
            child: EmptyState(
              icon: AppIcons.questions,
              title: context.l10n.noBanksForTest,
              message: context.l10n.noBanksForTestMessage,
            ),
          ),
        ],
      );
    }

    final composer = _drafts.isEmpty ? 0 : _drafts.length + 1;
    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      itemCount: composer + 2 + (_history.isEmpty ? 1 : _history.length),
      itemBuilder: (context, index) {
        if (index < composer) {
          if (index == 0) {
            return StudyHeading(
              context.l10n.activeTests,
              count: _drafts.length,
            );
          }
          final draft = _drafts[index - 1];
          return _buildDraftCard(context, draft.session, draft.chapter);
        }
        if (index == composer) {
          return _books.isEmpty
              ? const SizedBox.shrink()
              : _buildComposer(context);
        }
        if (index == composer + 1) {
          return Padding(
            padding: const EdgeInsets.only(top: 28, bottom: 10),
            child: StudyHeading(
              context.l10n.testHistory,
              count: _history.length,
            ),
          );
        }
        if (_history.isEmpty) return _buildHistoryEmpty(context);
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: _buildHistoryTile(context, _history[index - composer - 2]),
        );
      },
    );
  }

  Future<void> _chooseBook() async {
    final choice = await showStudyPicker<int>(
      context,
      title: context.l10n.questionBank,
      selected: _selectedBookId,
      options: [
        for (final book in _books)
          StudyOption(
            key: AppKeys.testBookOption(book.id),
            value: book.id,
            label: book.displayName,
          ),
      ],
    );
    if (!mounted || choice == null || !_bookMap.containsKey(choice.value)) {
      return;
    }
    await _onBookChanged(choice.value);
  }

  Future<void> _chooseScope() async {
    final bookId = _selectedBookId;
    final choice = await showStudyPicker<String?>(
      context,
      title: context.l10n.testScope,
      selected: _selectedNodeId,
      options: [
        StudyOption(
          key: AppKeys.testWholeBookOption,
          value: null,
          label: context.l10n.wholeBook,
        ),
        for (final (node, depth) in _flatNodes)
          StudyOption(
            key: AppKeys.testScopeOption(node.id),
            value: node.id,
            label: node.displayTitle,
            depth: depth,
          ),
      ],
    );
    if (!mounted || choice == null || bookId != _selectedBookId) return;
    setState(() => _selectedNodeId = choice.value);
  }

  Widget _picker({required bool book, required String value}) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return InkWell(
      key: book ? AppKeys.testHubBookPicker : AppKeys.testHubScopePicker,
      onTap: book ? _chooseBook : _chooseScope,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: scheme.primaryContainer,
                borderRadius: AppShapes.control,
              ),
              child: Icon(
                book ? AppIcons.bank : AppIcons.chapter,
                color: scheme.onPrimaryContainer,
                size: AppIconSize.list,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    book ? context.l10n.questionBank : context.l10n.testScope,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    value,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(AppIcons.next, color: scheme.onSurfaceVariant),
          ],
        ),
      ),
    );
  }

  Widget _buildDraftCard(
    BuildContext context,
    StudySession session,
    String? chapter,
  ) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final book =
        _bookMap[session.bookId]?.displayName ?? session.testBookName ?? '';
    final scope = session.nodeId == null
        ? l10n.wholeBook
        : chapter ?? l10n.testScope;
    final answered = TestSnapshot.decode(session.answersJson)
        .where((entry) => entry.isAnswered)
        .length;
    return AppCard(
      key: AppKeys.testDraftCard(session.id),
      margin: const EdgeInsets.only(top: 10, bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('$book · $scope', style: theme.textTheme.titleMedium),
          const SizedBox(height: 6),
          Text(
            l10n.testDraftProgress(
              answered,
              session.totalQuestions,
              Formatters.formatSeconds(session.elapsedSeconds),
            ),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 10),
          LinearProgressIndicator(
            value: session.totalQuestions > 0
                ? (answered / session.totalQuestions).clamp(0, 1)
                : 0,
            minHeight: 6,
            borderRadius: AppShapes.control,
          ),
          const SizedBox(height: 14),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                key: AppKeys.testResumeButton(session.id),
                style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
                icon: const Icon(AppIcons.start),
                label: Text(l10n.resumeTest),
                onPressed: () => _openTest(draft: session),
              ),
              TextButton(
                key: AppKeys.testDiscardButton(session.id),
                style: TextButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  foregroundColor: theme.colorScheme.error,
                ),
                onPressed: () => _discardTest(session),
                child: Text(l10n.discardTest),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildComposer(BuildContext context) {
    final settings = context.watch<SettingsRepository>();
    final count = _questionCounts.contains(settings.testQuestionCount)
        ? settings.testQuestionCount
        : _questionCounts.first;
    final alreadyActive = _drafts.any(
      (d) =>
          d.session.bookId == _selectedBookId &&
          d.session.nodeId == _selectedNodeId,
    );
    final scope = _flatNodes
        .where((e) => e.$1.id == _selectedNodeId)
        .firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StudyHeading(context.l10n.newTest),
        const SizedBox(height: 10),
        AppCard(
          margin: EdgeInsets.zero,
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              _picker(
                book: true,
                value: _bookMap[_selectedBookId]!.displayName,
              ),
              if (_flatNodes.isNotEmpty) ...[
                const Divider(height: 1, indent: 66),
                _picker(
                  book: false,
                  value: scope?.$1.displayTitle ?? context.l10n.wholeBook,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 20),
        if (alreadyActive)
          Text(context.l10n.testAlreadyActive)
        else ...[
          StudyHeading(context.l10n.testQuestionCount),
          const SizedBox(height: 10),
          StudyChoices<int>(
            selected: count,
            options: [
              for (final n in _questionCounts)
                StudyOption(
                  key: AppKeys.questionCountButton(n),
                  value: n,
                  label: '$n',
                ),
            ],
            onChanged: settings.setTestQuestionCount,
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            key: AppKeys.testHubStartButton,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
            ),
            onPressed: () => _openTest(count: count),
            icon: const Icon(AppIcons.start),
            label: Text(context.l10n.startTest),
          ),
        ],
      ],
    );
  }

  Widget _buildHistoryEmpty(BuildContext context) {
    final theme = Theme.of(context);
    return AppCard(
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
    final scheme = theme.colorScheme;
    final color = percent >= 60
        ? scheme.onTertiaryContainer
        : scheme.onErrorContainer;
    final bookName =
        session.testBookName ?? _bookMap[session.bookId]?.displayName ?? '';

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
      child: AppCard(
        margin: EdgeInsets.zero,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        onTap: () => _openResult(session),
        onLongPress: () async {
          if (await _confirmDelete()) _deleteSession(session);
        },
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact =
                constraints.maxWidth <
                220 + MediaQuery.textScalerOf(context).scale(56);
            final score = Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              decoration: BoxDecoration(
                color: percent >= 60
                    ? scheme.tertiaryContainer
                    : scheme.errorContainer,
                borderRadius: AppShapes.control,
              ),
              child: Text(
                '$percent%',
                style: theme.textTheme.titleSmall?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w800,
                ),
              ),
            );
            final details = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  bookName.isNotEmpty ? bookName : context.l10n.testTitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  context.l10n.testHistorySummary(
                    correct,
                    total,
                    Formatters.formatSeconds(session.elapsedSeconds),
                  ),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            );
            final time = Text(
              context.relativeTime(session.lastActiveTime),
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            );
            if (compact) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 12,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [score, time],
                  ),
                  const SizedBox(height: 8),
                  details,
                ],
              );
            }
            return Row(
              children: [
                score,
                const SizedBox(width: 12),
                Expanded(flex: 3, child: details),
                const SizedBox(width: 8),
                Flexible(fit: FlexFit.loose, child: time),
              ],
            );
          },
        ),
      ),
    );
  }
}
