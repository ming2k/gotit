import 'dart:math' as math;

import 'package:ezp/ezp.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../../core/constants/app_keys.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/database/app_database.dart';
import '../../../../data/models/node.dart';
import '../../../../data/models/question.dart';
import '../../../../data/models/question_search.dart';
import '../../../../data/models/user_answer.dart';
import '../../../../data/repositories/question_repository.dart';
import '../../../../data/repositories/user_answer_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../../common/markdown_view.dart';
import '../../../common/question_search_widgets.dart';
import 'choice_question_view.dart';
import 'flashcard_view.dart';
import 'question_stem.dart';

/// In-practice bottom sheet for searching the whole bank without leaving the
/// current question. Tapping a result opens an inline quick preview; questions
/// inside the active practice queue also expose a direct jump action.
class PracticeSearchSheet extends StatefulWidget {
  final int bookId;
  final List<Node> nodes;
  final Map<int, int> queueIndexByQuestionId;
  final int currentIndex;
  final Map<int, UserAnswer> queueAnswers;
  final String? imageBasePath;
  final bool isPreview;
  final bool autofocus;
  final ValueChanged<int> onJumpToQuestion;

  const PracticeSearchSheet({
    super.key,
    required this.bookId,
    required this.nodes,
    required this.queueIndexByQuestionId,
    required this.currentIndex,
    this.queueAnswers = const {},
    required this.onJumpToQuestion,
    this.imageBasePath,
    this.isPreview = false,
    this.autofocus = true,
  });

  @override
  State<PracticeSearchSheet> createState() => _PracticeSearchSheetState();

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties
      ..add(IntProperty('bookId', bookId))
      ..add(IntProperty('nodeCount', nodes.length))
      ..add(IntProperty('queueSize', queueIndexByQuestionId.length))
      ..add(IntProperty('currentIndex', currentIndex))
      ..add(IntProperty('queueAnswerCount', queueAnswers.length))
      ..add(FlagProperty('isPreview', value: isPreview, ifTrue: 'preview'))
      ..add(FlagProperty('autofocus', value: autofocus, ifTrue: 'autofocus'))
      ..add(
        ObjectFlagProperty<ValueChanged<int>>.has(
          'onJumpToQuestion',
          onJumpToQuestion,
        ),
      );
  }
}

class _PracticeSearchSheetState extends State<PracticeSearchSheet> {
  late final QuestionRepository _questionRepo;
  late final UserAnswerRepository _answerRepo;
  late final Map<String, String> _chapterTitles;

  final TextEditingController _searchController = TextEditingController();
  final _resultsController = ScrollController();
  final FocusNode _searchFocus = FocusNode(debugLabel: 'Practice search');

  Map<int, UserAnswer> _answersByQuestion = const {};
  String _query = '';
  Set<QuestionSearchField> _fields = QuestionSearchField.defaults;
  List<QuestionSearchHit> _hits = const [];
  bool _hasMore = false;
  bool _isSearching = false;
  int _searchGeneration = 0;

  Question? _peekedQuestion;
  bool _peekRevealAnswer = false;

  @override
  void initState() {
    super.initState();
    final db = context.read<AppDatabase>();
    _questionRepo = QuestionRepository(db);
    _answerRepo = UserAnswerRepository(db);
    _chapterTitles = _indexChapterTitles(widget.nodes);
    _loadAnswers();
  }

  @override
  void dispose() {
    _resultsController.dispose();
    _searchController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  Map<String, String> _indexChapterTitles(List<Node> nodes) {
    final map = <String, String>{};
    void walk(List<Node> list) {
      for (final node in list) {
        map[node.id] = node.displayTitle;
        walk(node.children);
      }
    }

    walk(nodes);
    return map;
  }

  // A missing answer in this paper is deliberately blank. Never reveal a
  // grade from another round just because the learner opened search.
  UserAnswer? _answerFor(int id) =>
      widget.queueIndexByQuestionId.containsKey(id)
      ? widget.queueAnswers[id]
      : _answersByQuestion[id];

  Future<void> _loadAnswers() async {
    try {
      final answers = await _answerRepo.getLatestAnswers(widget.bookId);
      if (!mounted) return;
      setState(() => _answersByQuestion = answers);
    } catch (_) {
      // Non-fatal: search remains usable without historical status badges.
    }
  }

  Future<void> _runSearch(String query, Set<QuestionSearchField> fields) async {
    if (query != _query && _resultsController.hasClients) {
      _resultsController.jumpTo(0);
    }
    final generation = ++_searchGeneration;
    setState(() {
      _query = query;
      _fields = fields;
      if (query.trim().isEmpty) {
        _isSearching = false;
        _hits = const [];
        _hasMore = false;
      } else {
        _isSearching = true;
      }
    });
    if (query.trim().isEmpty) return;
    try {
      final result = await _questionRepo.searchInBook(
        widget.bookId,
        query,
        fields: fields,
      );
      if (!mounted || generation != _searchGeneration) return;
      setState(() {
        _hits = result.hits;
        _hasMore = result.hasMore;
        _isSearching = false;
      });
    } catch (_) {
      if (!mounted || generation != _searchGeneration) return;
      setState(() {
        _hits = const [];
        _hasMore = false;
        _isSearching = false;
      });
    }
  }

  void _toggleField(QuestionSearchField field) {
    final next = toggleQuestionSearchField(_fields, field);
    if (next.length == _fields.length && next.containsAll(_fields)) return;
    _runSearch(_query, next);
  }

  void _includeExplanation() {
    if (_fields.contains(QuestionSearchField.explanation)) return;
    _runSearch(_query, {..._fields, QuestionSearchField.explanation});
  }

  void _openPeek(Question question) {
    _searchFocus.unfocus();
    final answer = _answerFor(question.id);
    setState(() {
      _peekedQuestion = question;
      _peekRevealAnswer = widget.isPreview || answer != null;
    });
  }

  void _exitPeek() {
    setState(() => _peekedQuestion = null);
  }

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.escape) {
      return KeyEventResult.ignored;
    }
    final editable = FocusManager.instance.primaryFocus?.context
        ?.findAncestorStateOfType<EditableTextState>();
    if (editable != null && !editable.textEditingValue.composing.isCollapsed) {
      return KeyEventResult.skipRemainingHandlers;
    }
    if (_peekedQuestion != null) {
      _exitPeek();
      return KeyEventResult.handled;
    }
    Navigator.of(context).maybePop();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final media = MediaQuery.of(context);
    final bottom = math.max(media.viewInsets.bottom, media.padding.bottom);

    return FocusScope(
      debugLabel: 'Practice search panel',
      autofocus: true,
      skipTraversal: true,
      onKeyEvent: _handleKey,
      child: Material(
        key: AppKeys.practiceSearchSheet,
        color: theme.colorScheme.surface,
        clipBehavior: Clip.antiAlias,
        borderRadius: AppShapes.sheet,
        child: Padding(
          padding: EdgeInsets.only(bottom: bottom),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final peek = _peekedQuestion;
              return ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight:
                      constraints.maxHeight * (peek == null ? 0.7 : 0.85),
                ),
                child: AnimatedSize(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.topCenter,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        margin: const EdgeInsets.only(top: 8, bottom: 4),
                        width: 36,
                        height: 4,
                        decoration: BoxDecoration(
                          color: theme.colorScheme.onSurfaceVariant.withValues(
                            alpha: 0.3,
                          ),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      Flexible(
                        child: peek == null
                            ? _buildSearchView(theme)
                            : _buildPeekView(theme, peek),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  void _jump(int index) {
    Navigator.of(context).pop();
    widget.onJumpToQuestion(index);
  }

  Widget _buildSearchView(ThemeData theme) {
    final total = widget.queueIndexByQuestionId.length;
    final query = _query.trim();
    final numeric = RegExp(r'^#?[0-9]+$').hasMatch(query);
    final number = numeric ? int.tryParse(query.replaceFirst('#', '')) : null;
    final canJump = number != null && number >= 1 && number <= total;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  key: AppKeys.practiceSearchField,
                  controller: _searchController,
                  focusNode: _searchFocus,
                  autofocus: widget.autofocus,
                  textInputAction: canJump
                      ? TextInputAction.go
                      : TextInputAction.search,
                  onSubmitted: (_) {
                    if (canJump) _jump(number - 1);
                  },
                  decoration: InputDecoration(
                    hintText: context.l10n.practiceSearchHint,
                    prefixIcon: const Icon(
                      AppIcons.search,
                      size: AppIconSize.list,
                    ),
                    suffixIcon: _query.isEmpty
                        ? null
                        : IconButton(
                            key: AppKeys.practiceClearSearchButton,
                            icon: const Icon(AppIcons.close),
                            tooltip: MaterialLocalizations.of(context)
                                .clearButtonTooltip,
                            onPressed: () {
                              _searchController.clear();
                              _runSearch('', _fields);
                            },
                          ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                  ),
                  onChanged: (value) => _runSearch(value, _fields),
                ),
              ),
              const SizedBox(width: 4),
              IconButton(
                key: AppKeys.practiceSearchCloseButton,
                icon: const Icon(AppIcons.close),
                tooltip: context.l10n.close,
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ),
        Flexible(
          child: CustomScrollView(
            shrinkWrap: true,
            controller: _resultsController,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            slivers: [
              if (numeric)
                SliverPadding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 4,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: canJump
                        ? FilledButton.tonal(
                            key: AppKeys.practiceSearchJumpButton,
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(48, 48),
                            ),
                            onPressed: () => _jump(number - 1),
                            child: Text(
                              context.l10n.searchJumpToQuestionNumber(number),
                            ),
                          )
                        : Text(context.l10n.questionRange(total)),
                  ),
                ),
              SliverToBoxAdapter(
                child: QuestionSearchScopeBar(
                  selectedFields: _fields,
                  onToggle: _toggleField,
                ),
              ),
              const SliverToBoxAdapter(child: Divider(height: 1)),
              _buildSearchResults(theme),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSearchResults(ThemeData theme) {
    if (_hits.isEmpty) {
      final empty = _query.trim().isEmpty;
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
          child: Column(
            children: [
              if (_isSearching)
                const LinearProgressIndicator()
              else
                Text(
                  empty
                      ? context.l10n.questionRange(
                          widget.queueIndexByQuestionId.length,
                        )
                      : context.l10n.noResults(_query),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              if (!empty &&
                  !_isSearching &&
                  !_fields.contains(QuestionSearchField.explanation)) ...[
                const SizedBox(height: 8),
                FilledButton.tonal(
                  key: AppKeys.questionSearchIncludeExplanation,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(48, 48),
                  ),
                  onPressed: _includeExplanation,
                  child: Text(context.l10n.searchAlsoIncludeExplanation),
                ),
              ],
            ],
          ),
        ),
      );
    }

    final terms = tokenizeSearchQuery(_query);
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
      sliver: SliverList.builder(
        itemCount: _hits.length + 1,
        itemBuilder: (context, index) {
          if (index == 0) {
            final countLabel = _hasMore
                ? context.l10n.searchResultsTruncated(_hits.length)
                : context.l10n.questionCount(_hits.length);
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                countLabel,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            );
          }

          final hit = _hits[index - 1];
          final question = hit.question;
          final queueIndex = widget.queueIndexByQuestionId[question.id];
          return QuestionSearchResultTile(
            hit: hit,
            terms: terms,
            answer: _answerFor(question.id),
            chapterTitle: _chapterTitles[question.nodeId],
            queuePosition: queueIndex == null ? null : queueIndex + 1,
            tileKey: AppKeys.practiceSearchResult(question.id),
            onTap: () => _openPeek(question),
          );
        },
      ),
    );
  }

  Widget _buildPeekView(ThemeData theme, Question question) {
    final answer = _answerFor(question.id);
    final queueIndex = widget.queueIndexByQuestionId[question.id];
    final chapterTitle = _chapterTitles[question.nodeId];
    final headerTitle = switch ((queueIndex, chapterTitle)) {
      (final idx?, final title?) when title.isNotEmpty =>
        '#${idx + 1} · $title',
      (final idx?, _) => '#${idx + 1}',
      (null, final title?) when title.isNotEmpty => title,
      _ => context.l10n.searchQuestionPreview,
    };
    final headerSubtitle = queueIndex == widget.currentIndex
        ? context.l10n.searchCurrentQuestion
        : (queueIndex == null ? context.l10n.searchOutsideCurrentSet : null);

    final canToggleReveal = !widget.isPreview && answer == null;
    final canJump = queueIndex != null && queueIndex != widget.currentIndex;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Row(
            children: [
              IconButton(
                key: AppKeys.practiceSearchPeekBackButton,
                icon: const Icon(AppIcons.back),
                tooltip: context.l10n.searchBackToResults,
                onPressed: _exitPeek,
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      headerTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (headerSubtitle != null)
                      Text(
                        headerSubtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              IconButton(
                key: AppKeys.practiceSearchCloseButton,
                icon: const Icon(AppIcons.close),
                tooltip: context.l10n.close,
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            child: _buildPeekBody(theme, question, answer),
          ),
        ),
        if (canToggleReveal || canJump) ...[
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            child: SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (canToggleReveal)
                    OutlinedButton.icon(
                      key: AppKeys.practiceSearchPeekRevealButton,
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(48, 48),
                      ),
                      onPressed: () => setState(
                        () => _peekRevealAnswer = !_peekRevealAnswer,
                      ),
                      icon: Icon(
                        _peekRevealAnswer
                            ? AppIcons.hideSecret
                            : AppIcons.preview,
                        size: AppIconSize.inline,
                      ),
                      label: Text(
                        _peekRevealAnswer
                            ? context.l10n.searchHideAnswer
                            : context.l10n.searchShowAnswer,
                      ),
                    ),
                  if (canJump)
                    FilledButton.icon(
                      key: AppKeys.practiceSearchPeekJumpButton,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(48, 48),
                      ),
                      onPressed: () => _jump(queueIndex),
                      icon: const Icon(
                        AppIcons.forward,
                        size: AppIconSize.inline,
                      ),
                      label: Text(
                        context.l10n.searchJumpToQuestionNumber(queueIndex + 1),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildPeekBody(
    ThemeData theme,
    Question question,
    UserAnswer? answer,
  ) {
    if (question.questionType == QuestionType.flashcard) {
      return FlashcardView(
        question: question,
        revealed: _peekRevealAnswer,
        imageBasePath: widget.imageBasePath,
        onReveal: _peekRevealAnswer
            ? null
            : () => setState(() => _peekRevealAnswer = true),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        QuestionStem(question: question, imageBasePath: widget.imageBasePath),
        const SizedBox(height: 16),
        if (question.choices.isNotEmpty)
          ChoiceQuestionView(
            question: question,
            responses: answer?.responses ?? const [],
            showAnswer: _peekRevealAnswer,
            showSubmitButton: false,
            imageBasePath: widget.imageBasePath,
          )
        else if (_peekRevealAnswer && question.hasAnswer)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              answer != null && answer.responses.isNotEmpty
                  ? context.l10n.yourAnswerCorrect(
                      answer.responseLabel,
                      question.answerLabel,
                    )
                  : context.l10n.answerLabel(question.answerLabel),
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        if (_peekRevealAnswer && question.explanation.trim().isNotEmpty) ...[
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.l10n.explanation,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                MarkdownView(
                  data: question.explanation,
                  imageBasePath: widget.imageBasePath,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
