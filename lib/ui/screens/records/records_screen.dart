import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_keys.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/book.dart';
import '../../../data/models/study_session.dart';
import '../../../data/repositories/book_repository.dart';
import '../../../data/repositories/study_session_repository.dart';
import '../../../l10n/l10n.dart';
import '../../common/error_state.dart';
import '../../common/empty_state.dart';
import '../../common/metric_card.dart';
import '../practice/practice_screen.dart';

class RecordsScreen extends StatefulWidget {
  final StudySessionRepository sessionRepository;
  final BookRepository bookRepository;

  const RecordsScreen({
    super.key,
    required this.sessionRepository,
    required this.bookRepository,
  });

  @override
  State<RecordsScreen> createState() => _RecordsScreenState();
}

class _RecordsScreenState extends State<RecordsScreen> {
  List<StudySession> _sessions = [];
  Map<int, Book> _bookMap = {};
  bool _isLoading = true;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final sessions = await widget.sessionRepository.getAllSessions();
      final books = await widget.bookRepository.getBooks();
      final bookMap = {for (final b in books) b.id: b};

      if (!mounted) return;
      setState(() {
        _sessions = sessions;
        _bookMap = bookMap;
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (_loadError != null) {
      return Scaffold(
        appBar: AppBar(title: Text(context.l10n.studyRecords)),
        body: ErrorState(onRetry: _loadData),
      );
    }

    if (_isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final totalSessions = _sessions.length;
    final completedSessions = _sessions.where((s) => s.isCompleted).length;
    final activeSessions = _sessions.where((s) => s.isActive).length;

    return Scaffold(
      appBar: AppBar(title: Text(context.l10n.studyRecords)),
      body: RefreshIndicator(
        onRefresh: _loadData,
        child: _sessions.isEmpty
            ? EmptyState(
                icon: Icons.history_rounded,
                title: context.l10n.noStudyHistory,
                message: context.l10n.noStudyHistoryMessage,
              )
            : ListView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: MetricCard(
                          label: context.l10n.total,
                          value: '$totalSessions',
                          icon: Icons.timer_rounded,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: MetricCard(
                          label: context.l10n.completed,
                          value: '$completedSessions',
                          valueColor: AppColors.successColor,
                          icon: Icons.check_circle_outline_rounded,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: MetricCard(
                          label: context.l10n.active,
                          value: '$activeSessions',
                          valueColor: AppColors.seedColor,
                          icon: Icons.play_arrow_rounded,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Text(
                    context.l10n.history,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ..._sessions.map((s) {
                    final book = _bookMap[s.bookId];
                    final bookName =
                        book?.displayName ??
                        context.l10n.questionBankHash(s.bookId);

                    return Card(
                      key: AppKeys.recordItem(s.id),
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: s.mode == 'Test'
                                ? AppColors.warningColor.withValues(alpha: 0.15)
                                : AppColors.seedColor.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            s.mode == 'Test'
                                ? Icons.timer_rounded
                                : Icons.edit_note_rounded,
                            color: s.mode == 'Test'
                                ? AppColors.warningColor
                                : AppColors.seedColor,
                            size: 20,
                          ),
                        ),
                        title: Text(
                          bookName,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          context.l10n.sessionProgress(
                            context.sessionModeLabel(s.mode),
                            s.currentIndex + 1,
                            s.totalQuestions,
                            Formatters.formatRelativeDate(s.lastActiveTime),
                          ),
                          style: TextStyle(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontSize: 12,
                          ),
                        ),
                        trailing: s.isActive
                            ? FilledButton.tonal(
                                key: AppKeys.recordResumeButton(s.id),
                                style: FilledButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                                onPressed: () {
                                  Navigator.of(context, rootNavigator: true)
                                      .push(
                                        MaterialPageRoute(
                                          builder: (_) => PracticeScreen(
                                            bookId: s.bookId,
                                            mode: s.mode,
                                          ),
                                        ),
                                      )
                                      .then((_) => _loadData());
                                },
                                child: Text(context.l10n.resume),
                              )
                            : const Icon(
                                Icons.check_rounded,
                                color: Colors.grey,
                                size: 20,
                              ),
                      ),
                    );
                  }),
                ],
              ),
      ),
    );
  }
}
