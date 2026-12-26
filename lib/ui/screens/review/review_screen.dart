import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_keys.dart';
import '../../../core/theme/app_icons.dart';
import '../../../data/models/book.dart';
import '../../../data/models/practice_scope.dart';
import '../../../data/repositories/book_repository.dart';
import '../../../data/repositories/review_repository.dart';
import '../../../l10n/l10n.dart';
import '../../common/empty_state.dart';
import '../../common/error_state.dart';
import '../../common/app_card.dart';
import '../../common/study_controls.dart';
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

    final scheme = theme.colorScheme;
    final mistakes = _selected == ReviewSet.mistakes;
    final accent = mistakes
        ? scheme.onErrorContainer
        : scheme.brightness == Brightness.dark
        ? const Color(0xFFFFD572)
        : const Color(0xFF885400);
    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      itemCount: visible.length + 2,
      itemBuilder: (context, index) {
        if (index == 0) {
          return StudyChoices<ReviewSet>(
            selected: _selected,
            options: [
              StudyOption(
                key: AppKeys.reviewSegmentMistakes,
                value: ReviewSet.mistakes,
                label: '${context.l10n.reviewMistakes} ($totalMistakes)',
              ),
              StudyOption(
                key: AppKeys.reviewSegmentStarred,
                value: ReviewSet.starred,
                label: '${context.l10n.reviewStarred} ($totalStarred)',
              ),
            ],
            onChanged: (value) => setState(() => _selected = value),
          );
        }
        if (index == 1) {
          if (visible.isEmpty) {
            return EmptyState(
              icon: mistakes ? AppIcons.complete : AppIcons.star,
              title: mistakes
                  ? context.l10n.noMistakes
                  : context.l10n.noStarred,
              message: mistakes
                  ? context.l10n.noMistakesMessage
                  : context.l10n.noStarredMessage,
            );
          }
          return Padding(
            padding: const EdgeInsets.only(top: 24, bottom: 10),
            child: StudyHeading(
              context.l10n.questionBanks,
              count: visible.length,
            ),
          );
        }
        final (book, count) = visible[index - 2];
        return AppCard(
          key: AppKeys.reviewBookTile(book.id),
          margin: const EdgeInsets.only(bottom: 10),
          onTap: () => _practice(book),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      book.displayName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Icon(
                          mistakes ? AppIcons.reviewMistakes : AppIcons.starred,
                          size: AppIconSize.inline,
                          color: accent,
                        ),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            context.l10n.questionCount(count),
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: accent,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Icon(
                AppIcons.next,
                size: AppIconSize.list,
                color: scheme.onSurfaceVariant,
              ),
            ],
          ),
        );
      },
    );
  }
}
