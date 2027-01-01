import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_keys.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/database/app_database.dart';
import '../../../data/models/practice_round.dart';
import '../../../data/models/practice_scope.dart';
import '../../../data/models/question.dart';
import '../../../data/models/test_snapshot.dart';
import '../../../data/models/user_answer.dart';
import '../../../data/repositories/review_repository.dart';
import '../../../data/repositories/settings_repository.dart';
import '../../../data/repositories/study_session_repository.dart';
import '../../../domain/services/package_service.dart';
import '../../../l10n/l10n.dart';
import '../../../platform/app_paths.dart';
import '../../common/error_state.dart';
import '../../common/markdown_view.dart';
import '../../common/confirmation_dialog.dart';
import '../../common/app_card.dart';
import '../../common/study_controls.dart';
import '../practice/components/choice_question_view.dart';
import '../practice/components/tutor_sheet.dart';
import '../practice/practice_screen.dart';

/// Score, counts, and per-question review of one simulated test.
///
/// Shared by a just-submitted test (`TestScreen`) and a past one
/// ([TestResultScreen]) so both read identically.
class TestResultView extends StatelessWidget {
  final List<Question> questions;
  final Map<int, UserAnswer> answers;
  final int elapsedSeconds;
  final String? imageBasePath;
  final Set<int> starredIds;
  final ValueChanged<Question>? onToggleStar;
  final ValueChanged<Question>? onAskAi;
  final VoidCallback? onPracticeMistakes;
  final VoidCallback onDone;

  const TestResultView({
    super.key,
    required this.questions,
    required this.answers,
    required this.elapsedSeconds,
    required this.onPracticeMistakes,
    required this.onDone,
    this.imageBasePath,
    this.starredIds = const {},
    this.onToggleStar,
    this.onAskAi,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final total = questions.length;
    final correctCount = answers.values
        .where((a) => a.isCorrect == true)
        .length;
    final wrongCount = answers.values.where((a) => a.isCorrect == false).length;
    final unanswered = total - correctCount - wrongCount;
    final accuracy = total > 0 ? (correctCount / total * 100).round() : 0;

    final scoreColor = accuracy >= 60
        ? theme.colorScheme.onTertiaryContainer
        : theme.colorScheme.onErrorContainer;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        AppCard(
          key: AppKeys.testScoreCard,
          margin: EdgeInsets.zero,
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 18),
          child: Column(
            children: [
              Text(
                context.l10n.accuracy,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              Text(
                '$accuracy%',
                style:
                    (MediaQuery.textScalerOf(context).scale(45) * 4 >
                                MediaQuery.sizeOf(context).width - 68
                            ? theme.textTheme.headlineMedium
                            : theme.textTheme.displayMedium)
                        ?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: scoreColor,
                        ),
              ),
              const SizedBox(height: 4),
              Text(
                accuracy >= 80
                    ? context.l10n.excellentWork
                    : (accuracy >= 60
                          ? context.l10n.passed
                          : context.l10n.needsMorePractice),
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                context.l10n.timeSpent(
                  Formatters.formatSeconds(elapsedSeconds),
                ),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 20),
              ExcludeSemantics(
                child: ClipRRect(
                  borderRadius: AppShapes.control,
                  child: SizedBox(
                    height: 8,
                    child: Row(
                      children: [
                        if (correctCount > 0)
                          Expanded(
                            flex: correctCount,
                            child: ColoredBox(
                              color: theme.colorScheme.tertiary,
                              child: const SizedBox.expand(),
                            ),
                          ),
                        if (wrongCount > 0)
                          Expanded(
                            flex: wrongCount,
                            child: ColoredBox(
                              color: theme.colorScheme.error,
                              child: const SizedBox.expand(),
                            ),
                          ),
                        if (unanswered > 0)
                          Expanded(
                            flex: unanswered,
                            child: ColoredBox(
                              color: theme.colorScheme.surfaceContainerHighest,
                              child: const SizedBox.expand(),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: _Stat(
                      label: context.l10n.correct,
                      value: correctCount,
                      color: theme.colorScheme.onTertiaryContainer,
                    ),
                  ),
                  Expanded(
                    child: _Stat(
                      label: context.l10n.wrong,
                      value: wrongCount,
                      color: theme.colorScheme.onErrorContainer,
                    ),
                  ),
                  Expanded(
                    child: _Stat(
                      label: context.l10n.unanswered,
                      value: unanswered,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (wrongCount > 0 && onPracticeMistakes != null) ...[
          FilledButton(
            key: AppKeys.testPracticeMistakesButton,
            style: _actionStyle(FilledButton.styleFrom),
            onPressed: onPracticeMistakes,
            child: Text(context.l10n.practiceTestMistakes),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            key: AppKeys.testFinishButton,
            style: _actionStyle(OutlinedButton.styleFrom),
            onPressed: onDone,
            child: Text(context.l10n.done),
          ),
        ] else
          FilledButton(
            key: AppKeys.testFinishButton,
            style: _actionStyle(FilledButton.styleFrom),
            onPressed: onDone,
            child: Text(context.l10n.done),
          ),
        const SizedBox(height: 24),
        StudyHeading(context.l10n.questionReview, count: total),
        const SizedBox(height: 10),
        for (final (index, question) in questions.indexed)
          _ReviewTile(
            index: index,
            question: question,
            answer: answers[question.id],
            imageBasePath: imageBasePath,
            starred: starredIds.contains(question.id),
            onToggleStar: onToggleStar,
            onAskAi: onAskAi,
          ),
      ],
    );
  }

  static ButtonStyle _actionStyle(
    ButtonStyle Function({Size? minimumSize, OutlinedBorder? shape}) styleFrom,
  ) => styleFrom(
    minimumSize: const Size.fromHeight(52),
    shape: const RoundedRectangleBorder(borderRadius: AppShapes.control),
  );

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties
      ..add(IntProperty('questionCount', questions.length))
      ..add(IntProperty('answeredCount', answers.length))
      ..add(IntProperty('starredCount', starredIds.length, defaultValue: 0))
      ..add(IntProperty('elapsedSeconds', elapsedSeconds, unit: 's'))
      ..add(
        ObjectFlagProperty<ValueChanged<Question>>.has(
          'onToggleStar',
          onToggleStar,
        ),
      )
      ..add(ObjectFlagProperty<ValueChanged<Question>>.has('onAskAi', onAskAi))
      ..add(
        ObjectFlagProperty<VoidCallback>.has(
          'onPracticeMistakes',
          onPracticeMistakes,
        ),
      )
      ..add(ObjectFlagProperty<VoidCallback>.has('onDone', onDone));
  }
}

class _Stat extends StatelessWidget {
  final String label;
  final int value;
  final Color color;

  const _Stat({required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Text(
          '$value',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          textAlign: TextAlign.center,
          style: theme.textTheme.labelMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _ReviewTile extends StatelessWidget {
  final int index;
  final Question question;
  final UserAnswer? answer;
  final String? imageBasePath;
  final bool starred;
  final ValueChanged<Question>? onToggleStar;
  final ValueChanged<Question>? onAskAi;

  const _ReviewTile({
    required this.index,
    required this.question,
    required this.answer,
    required this.imageBasePath,
    required this.starred,
    required this.onToggleStar,
    required this.onAskAi,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final stem = question.displayStem;
    final answer = this.answer;
    final isUnanswered = answer == null || answer.isCorrect == null;
    final isCorrect = answer?.isCorrect == true;

    final statusColor = isUnanswered
        ? theme.colorScheme.onSurfaceVariant
        : (isCorrect
              ? theme.colorScheme.onTertiaryContainer
              : theme.colorScheme.onErrorContainer);
    final noBorder = const RoundedRectangleBorder(side: BorderSide.none);

    return AppCard(
      margin: const EdgeInsets.only(bottom: 8),
      padding: EdgeInsets.zero,
      child: ExpansionTile(
        key: AppKeys.testReviewItem(question.id),
        shape: noBorder,
        collapsedShape: noBorder,
        tilePadding: const EdgeInsets.fromLTRB(12, 2, 12, 2),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        leading: Container(
          constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
          padding: const EdgeInsets.symmetric(horizontal: 4),
          decoration: BoxDecoration(
            color: isUnanswered
                ? theme.colorScheme.surfaceContainerHighest
                : statusColor.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: Text(
              '${index + 1}',
              style: theme.textTheme.labelMedium?.copyWith(
                color: statusColor,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
        title: Row(
          children: [
            Expanded(
              child: Text(
                stem,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            if (starred) ...[
              const SizedBox(width: 6),
              const Icon(
                AppIcons.starred,
                size: AppIconSize.caption,
                color: AppColors.warningColor,
              ),
            ],
          ],
        ),
        subtitle: Text(
          isUnanswered
              ? context.l10n.notAnsweredAnswer(question.answerLabel)
              : context.l10n.yourAnswerCorrect(
                  answer.responseLabel,
                  question.answerLabel,
                ),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodySmall?.copyWith(color: statusColor),
        ),
        children: [
          if (question.displayPassage case final passage?)
            MarkdownView(data: passage, imageBasePath: imageBasePath),
          MarkdownView(data: stem, imageBasePath: imageBasePath),
          if (question.choices.isNotEmpty) ...[
            const SizedBox(height: 12),
            ChoiceQuestionView(
              question: question,
              responses: answer?.responses ?? const [],
              showAnswer: true,
              imageBasePath: imageBasePath,
            ),
          ],
          if (question.explanation.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    context.l10n.explanationColon,
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  MarkdownView(
                    data: question.explanation,
                    imageBasePath: imageBasePath,
                  ),
                ],
              ),
            ),
          ],
          if (onToggleStar != null || onAskAi != null) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (onToggleStar case final toggleStar?)
                  OutlinedButton.icon(
                    key: AppKeys.testReviewStarButton(question.id),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: () => toggleStar(question),
                    icon: Icon(
                      starred ? AppIcons.starred : AppIcons.star,
                      size: AppIconSize.inline,
                      color: starred ? AppColors.warningColor : null,
                    ),
                    label: Text(
                      starred ? context.l10n.unstar : context.l10n.star,
                    ),
                  ),
                if (onAskAi case final askAi?)
                  FilledButton.tonalIcon(
                    key: AppKeys.testReviewAskAiButton(question.id),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: () => askAi(question),
                    icon: const Icon(AppIcons.tutor, size: AppIconSize.inline),
                    label: Text(context.l10n.aiTutor),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// A past test reopened from the Test hub's history.
class TestResultScreen extends StatefulWidget {
  final int sessionId;

  const TestResultScreen({super.key, required this.sessionId});

  static Future<void> open(BuildContext context, {required int sessionId}) {
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TestResultScreen(sessionId: sessionId),
      ),
    );
  }

  @override
  State<TestResultScreen> createState() => _TestResultScreenState();

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties.add(IntProperty('sessionId', sessionId));
  }
}

class _TestResultScreenState extends State<TestResultScreen> {
  late final AppDatabase _database;
  late final PackageService _packages;
  TutorSheetHost? _tutor;
  String? _packageHash;
  int? _bookId;
  List<Question> _questions = const [];
  Map<int, UserAnswer> _answers = const {};
  Set<int> _starredIds = {};
  final Set<int> _starring = {};
  int _elapsedSeconds = 0;
  String? _imageBasePath;
  bool _isLoading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _database = context.read<AppDatabase>();
    _packages = PackageService(
      paths: context.read<AppPaths>(),
      database: _database,
    );
    _load();
  }

  @override
  void dispose() {
    _tutor?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _failed = false;
    });
    try {
      final session = await StudySessionRepository(_database)
          .getSessionById(widget.sessionId);
      if (session == null ||
          session.mode != StudySessionRepository.modeTest ||
          !session.isCompleted) {
        if (mounted) Navigator.of(context).pop();
        return;
      }
      final entries = TestSnapshot.decode(session.answersJson);
      final byId = await StudySessionRepository(_database)
          .getTestQuestions(session.id);
      final imageBasePath = await _packages.getPackageImagePath(
        session.testPackageHash ?? '',
      );
      final starredIds = session.bookId == null
          ? <int>{}
          : await ReviewRepository(_database).getStarredIds(session.bookId!);
      if (!mounted) return;
      setState(() {
        _packageHash = session.testPackageHash;
        _bookId = session.bookId;
        _questions = [
          for (final e in entries)
            byId[e.questionId] ??
                Question(
                  id: e.questionId,
                  bookId: session.bookId ?? 0,
                  content: context.l10n.archivedQuestionUnavailable,
                ),
        ];
        _answers = {
          for (final e in entries)
            if (e.isAnswered)
              e.questionId: e.toAnswer(
                bookId: byId[e.questionId]?.bookId ?? session.bookId ?? 0,
                answeredAt: session.lastActiveTime,
              ),
        };
        _starredIds = starredIds;
        _elapsedSeconds = session.elapsedSeconds;
        _imageBasePath = imageBasePath;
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

  Future<void> _toggleStar(Question question) async {
    final bookId = _bookId;
    if (bookId == null || _starring.contains(question.id)) return;
    final next = !_starredIds.contains(question.id);
    setState(() {
      _starring.add(question.id);
      if (next) {
        _starredIds.add(question.id);
      } else {
        _starredIds.remove(question.id);
      }
    });
    try {
      await ReviewRepository(_database).setStarred(bookId, question.id, next);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        if (next) {
          _starredIds.remove(question.id);
        } else {
          _starredIds.add(question.id);
        }
      });
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(context.l10n.libraryWriteError)));
    } finally {
      if (mounted) setState(() => _starring.remove(question.id));
    }
  }

  void _askAi(Question question) {
    final tutor = _tutor ??= TutorSheetHost(
      database: _database,
      settings: context.read<SettingsRepository>(),
    );
    tutor.open(context, question: question, answer: _answers[question.id]);
  }

  Future<void> _delete() async {
    final confirmed = await ConfirmationDialog.show(
      context: context,
      title: context.l10n.deleteTestRecord,
      message: context.l10n.deleteTestRecordMessage,
      confirmText: context.l10n.delete,
      isDestructive: true,
    );
    if (!confirmed) return;
    await StudySessionRepository(_database).deleteSession(widget.sessionId);
    await _packages.deletePackage(_packageHash ?? '');
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final bookId = _bookId;
    return Scaffold(
      appBar: AppBar(
        title: Text(context.l10n.testResults),
        actions: [
          if (!_isLoading && !_failed)
            IconButton(
              key: AppKeys.testResultDeleteButton,
              tooltip: context.l10n.delete,
              icon: const Icon(AppIcons.delete),
              onPressed: _delete,
            ),
          const SizedBox(width: 4),
        ],
      ),
      body: _failed
          ? ErrorState(onRetry: _load)
          : _isLoading
          ? const Center(child: CircularProgressIndicator())
          : TestResultView(
              questions: _questions,
              answers: _answers,
              elapsedSeconds: _elapsedSeconds,
              imageBasePath: _imageBasePath,
              starredIds: _starredIds,
              onToggleStar: bookId == null ? null : _toggleStar,
              onAskAi: bookId == null ? null : _askAi,
              onPracticeMistakes: bookId == null
                  ? null
                  : () {
                      final wrongIds = [
                        for (final q in _questions)
                          if (_answers[q.id]?.isCorrect == false) q.id,
                      ];
                      if (wrongIds.isEmpty) return;
                      PracticeScreen.open(
                        context,
                        bookId: bookId,
                        scope: QuestionIdsScope(wrongIds),
                        selectedOrigin: SelectedOrigin.testMistakes,
                      );
                    },
              onDone: () => Navigator.of(context).pop(),
            ),
    );
  }
}
