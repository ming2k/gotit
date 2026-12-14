import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_keys.dart';
import '../../../data/models/book.dart';
import '../../../data/models/practice_scope.dart';
import '../../../data/repositories/book_repository.dart';
import '../../../data/repositories/review_repository.dart';
import '../../../l10n/l10n.dart';
import '../../common/empty_state.dart';
import '../../common/error_state.dart';
import '../../common/mnemora_card.dart';
import '../practice/practice_screen.dart';

/// Minimalist review surface: mistakes and starred questions grouped by book
/// behind a single segmented toggle (ADR-0018).
class ReviewScreen extends StatefulWidget {
  final BookRepository bookRepository;
  final ReviewRepository reviewRepository;

  /// Bumped by the shell when the tab is shown, because practice launched
  /// from another tab changes every count.
  final Listenable? refreshSignal;

  const ReviewScreen({
    super.key,
    required this.bookRepository,
    required this.reviewRepository,
    this.refreshSignal,
  });

  @override
  State<ReviewScreen> createState() => _ReviewScreenState();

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

class _ReviewScreenState extends State<ReviewScreen> {
  ReviewSet _selected = ReviewSet.mistakes;
  List<(Book, ReviewCounts)> _entries = const [];
  bool _isLoading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    widget.refreshSignal?.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    widget.refreshSignal?.removeListener(_load);
    super.dispose();
  }

  /// Reloads silently over the current content; the spinner is shown only
  /// before the first load and when retrying after an error.
  Future<void> _load() async {
    if (_failed) {
      setState(() {
        _isLoading = true;
        _failed = false;
      });
    }
    try {
      final books = await widget.bookRepository.getBooks();
      final counts = await widget.reviewRepository.getCounts(
        bookIds: [for (final book in books) book.id],
      );
      if (!mounted) return;
      setState(() {
        _entries = [
          for (final book in books)
            (book, counts[book.id] ?? ReviewCounts.empty),
        ];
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

  Future<void> _practice(Book book) async {
    await PracticeScreen.open(
      context,
      bookId: book.id,
      scope: ReviewScope(_selected),
    );
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.l10n.navReview)),
      body: _failed
          ? ErrorState(onRetry: _load)
          : _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(onRefresh: _load, child: _buildBody(context)),
    );
  }

  Widget _buildBody(BuildContext context) {
    final theme = Theme.of(context);
    var totalMistakes = 0;
    var totalStarred = 0;
    for (final (_, counts) in _entries) {
      totalMistakes += counts.mistakes;
      totalStarred += counts.starred;
    }

    final visible = [
      for (final (book, counts) in _entries)
        if (counts.of(_selected) > 0) (book, counts.of(_selected)),
    ];

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: SizedBox(
            width: double.infinity,
            child: SegmentedButton<ReviewSet>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment<ReviewSet>(
                  value: ReviewSet.mistakes,
                  label: Text(
                    '${context.l10n.reviewMistakes} ($totalMistakes)',
                    key: AppKeys.reviewSegmentMistakes,
                  ),
                ),
                ButtonSegment<ReviewSet>(
                  value: ReviewSet.starred,
                  label: Text(
                    '${context.l10n.reviewStarred} ($totalStarred)',
                    key: AppKeys.reviewSegmentStarred,
                  ),
                ),
              ],
              selected: {_selected},
              onSelectionChanged: (selection) {
                setState(() => _selected = selection.first);
              },
            ),
          ),
        ),
        Expanded(
          child: visible.isEmpty
              ? ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  children: [
                    SizedBox(
                      height: 360,
                      child: EmptyState(
                        icon: _selected == ReviewSet.mistakes
                            ? Icons.check_circle_outline_rounded
                            : Icons.star_outline_rounded,
                        title: _selected == ReviewSet.mistakes
                            ? context.l10n.noMistakes
                            : context.l10n.noStarred,
                        message: _selected == ReviewSet.mistakes
                            ? context.l10n.noMistakesMessage
                            : context.l10n.noStarredMessage,
                      ),
                    ),
                  ],
                )
              : ListView.builder(
                  padding: const EdgeInsets.only(top: 4, bottom: 24),
                  itemCount: visible.length,
                  itemBuilder: (context, index) {
                    final (book, count) = visible[index];
                    return MnemoraCard(
                      key: AppKeys.reviewBookTile(book.id),
                      margin: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 5,
                      ),
                      padding: EdgeInsets.zero,
                      onTap: () => _practice(book),
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 4,
                        ),
                        title: Text(
                          book.displayName,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          context.l10n.questionCount(count),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        trailing: Icon(
                          Icons.chevron_right_rounded,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
