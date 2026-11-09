import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/constants/app_keys.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/book.dart';
import '../../../data/models/question.dart';
import '../../../data/models/question_type.dart';
import '../../../data/models/study_session.dart';
import '../../../data/models/user_answer.dart';
import '../../../data/repositories/book_repository.dart';
import '../../../data/repositories/question_repository.dart';
import '../../../data/repositories/settings_repository.dart';
import '../../../data/repositories/study_session_repository.dart';
import '../../../domain/import/cloze_template.dart';
import '../../../domain/services/package_service.dart';
import '../../common/confirmation_dialog.dart';
import '../../common/empty_state.dart';
import '../../common/markdown_view.dart';
import '../../common/metric_card.dart';
import '../practice/components/cloze_input_view.dart';
import '../practice/components/quiz_choice_card.dart';

class TestScreen extends StatefulWidget {
  final int bookId;

  const TestScreen({super.key, required this.bookId});

  @override
  State<TestScreen> createState() => _TestScreenState();
}

class _TestScreenState extends State<TestScreen> {
  final BookRepository _bookRepo = BookRepository();
  final QuestionRepository _questionRepo = QuestionRepository();
  final StudySessionRepository _sessionRepo = StudySessionRepository();
  final PackageService _packageService = PackageService();

  Book? _book;
  List<Question> _questions = [];
  final Map<int, UserAnswer> _answers = {};
  int _currentIndex = 0;
  int _elapsedSeconds = 0;
  int _sessionId = -1;
  String? _imageBasePath;
  Timer? _timer;
  bool _isLoading = true;
  bool _isSubmitted = false;

  @override
  void initState() {
    super.initState();
    _loadTest();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _loadTest() async {
    final settings = context.read<SettingsRepository>();
    setState(() => _isLoading = true);
    final book = await _bookRepo.getBookById(widget.bookId);
    if (book == null) {
      if (mounted) Navigator.of(context).pop();
      return;
    }

    _imageBasePath = await _packageService.getPackageImagePath(book.contentHash);

    final answerable = (await _questionRepo.getAnswerableQuestions(widget.bookId))
        .where((q) => q.questionType != QuestionType.flashcard)
        .toList()
      ..shuffle();

    final count = settings.testQuestionCount.clamp(1, answerable.length);
    final selectedQuestions = answerable.take(count).toList();

    final now = DateTime.now().millisecondsSinceEpoch;
    final sessionId = await _sessionRepo.saveSession(
      StudySession(
        bookId: widget.bookId,
        mode: 'Test',
        startTime: now,
        lastActiveTime: now,
        currentIndex: 0,
        totalQuestions: selectedQuestions.length,
      ),
    );

    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!_isSubmitted && mounted) {
        setState(() => _elapsedSeconds++);
      }
    });

    if (!mounted) return;
    setState(() {
      _book = book;
      _questions = selectedQuestions;
      _sessionId = sessionId;
      _isLoading = false;
    });
  }

  void _answerQuestion(List<String> responses, bool? isCorrect) {
    if (_isSubmitted || _currentIndex >= _questions.length) return;
    final q = _questions[_currentIndex];

    setState(() {
      _answers[q.id] = UserAnswer(
        questionId: q.id,
        bookId: widget.bookId,
        responses: responses,
        isCorrect: isCorrect,
        answeredAt: DateTime.now().millisecondsSinceEpoch,
      );
    });

    if (_sessionId > 0) {
      _sessionRepo.updateSessionProgress(_sessionId, _currentIndex, _questions.length);
    }
  }

  Future<void> _finishTest() async {
    final confirmed = await ConfirmationDialog.show(
      context: context,
      title: 'Submit Test',
      message: 'Are you ready to submit your test? You have answered ${_answers.length} of ${_questions.length} questions.',
      confirmText: 'Submit',
    );

    if (confirmed) {
      _timer?.cancel();
      setState(() => _isSubmitted = true);

      if (_sessionId > 0) {
        await _sessionRepo.updateSessionProgress(
          _sessionId,
          _currentIndex,
          _questions.length,
          isCompleted: true,
          isActive: false,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (_isLoading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    if (_questions.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Test')),
        body: const EmptyState(
          icon: Icons.quiz_rounded,
          title: 'Not enough questions to generate test',
        ),
      );
    }

    if (_isSubmitted) {
      return _buildResultsView();
    }

    final total = _questions.length;
    final currentQ = _questions[_currentIndex];
    final currentAns = _answers[currentQ.id];
    final stem = currentQ.questionType == QuestionType.cloze
        ? ClozeTemplate.parse(currentQ.content).stemMarkdown
        : currentQ.content;

    return Scaffold(
      appBar: AppBar(
        title: Text('${_book?.displayName ?? "Test"} (${_currentIndex + 1}/$total)'),
        actions: [
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                Formatters.formatSeconds(_elapsedSeconds),
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              ),
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            key: AppKeys.testSubmitTopButton,
            onPressed: _finishTest,
            child: const Text('Submit'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        children: [
          LinearProgressIndicator(value: (_currentIndex + 1) / total),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  MarkdownView(
                    data: stem,
                    imageBasePath: _imageBasePath,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 20),
                  if (currentQ.choices.isEmpty)
                    ClozeInputView(
                      question: currentQ,
                      responses: currentAns?.responses ?? const [],
                      showAnswer: false,
                      onSubmit: (responses) =>
                          _answerQuestion(responses, currentQ.isCorrectResponse(responses)),
                    )
                  else
                    Column(
                      children: currentQ.choices.map((choice) {
                        final isSelected =
                            currentAns?.responses.contains(choice.key) ?? false;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: QuizChoiceCard(
                            key: AppKeys.quizChoiceCard(choice.key),
                            choice: choice,
                            isSelected: isSelected,
                            showAnswer: false,
                            isCorrectChoice: false,
                            imageBasePath: _imageBasePath,
                            onTap: () => _answerQuestion(
                              [choice.key],
                              currentQ.isCorrectChoiceKey(choice.key),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                ],
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              border: Border(top: BorderSide(color: theme.colorScheme.outlineVariant)),
            ),
            child: SafeArea(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  FilledButton.tonal(
                    key: AppKeys.testPrevButton,
                    onPressed: _currentIndex > 0
                        ? () => setState(() => _currentIndex--)
                        : null,
                    child: const Text('Previous'),
                  ),
                  Text('${_answers.length} answered'),
                  FilledButton(
                    key: AppKeys.testNextButton,
                    onPressed: _currentIndex < total - 1
                        ? () => setState(() => _currentIndex++)
                        : _finishTest,
                    child: Text(_currentIndex < total - 1 ? 'Next' : 'Submit'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResultsView() {
    final theme = Theme.of(context);
    final total = _questions.length;
    final correctCount = _answers.values.where((a) => a.isCorrect == true).length;
    final wrongCount = _answers.values.where((a) => a.isCorrect == false).length;
    final unanswered = total - _answers.length;
    final accuracy = total > 0 ? (correctCount / total * 100).round() : 0;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Test Results'),
        automaticallyImplyLeading: false,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              children: [
                Text(
                  '$accuracy%',
                  style: theme.textTheme.displayMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: accuracy >= 60 ? AppColors.successColor : AppColors.errorColor,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  accuracy >= 80
                      ? 'Excellent work!'
                      : (accuracy >= 60 ? 'Passed!' : 'Needs more practice'),
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Time spent: ${Formatters.formatSeconds(_elapsedSeconds)}',
                  style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: MetricCard(
                  label: 'Correct',
                  value: '$correctCount',
                  valueColor: AppColors.successColor,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: MetricCard(
                  label: 'Wrong',
                  value: '$wrongCount',
                  valueColor: AppColors.errorColor,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: MetricCard(
                  label: 'Unanswered',
                  value: '$unanswered',
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Text(
            'Question Review',
            style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          ..._questions.asMap().entries.map((entry) {
            final idx = entry.key;
            final q = entry.value;
            final ans = _answers[q.id];
            final isCorrect = ans?.isCorrect == true;
            final isUnanswered = ans == null;

            return Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: ExpansionTile(
                leading: CircleAvatar(
                  radius: 14,
                  backgroundColor: isUnanswered
                      ? theme.colorScheme.surfaceContainerHighest
                      : (isCorrect ? AppColors.successColor : AppColors.errorColor),
                  child: Text(
                    '${idx + 1}',
                    style: TextStyle(
                      fontSize: 12,
                      color: isUnanswered ? theme.colorScheme.onSurface : Colors.white,
                    ),
                  ),
                ),
                title: Text(
                  q.content,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  isUnanswered
                      ? 'Not answered • Answer: ${q.answerLabel}'
                      : 'Your answer: ${ans.responseLabel} • Correct: ${q.answerLabel}',
                  style: TextStyle(
                    color: isCorrect ? AppColors.successColor : AppColors.errorColor,
                    fontSize: 12,
                  ),
                ),
                children: [
                  Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        MarkdownView(data: q.content, imageBasePath: _imageBasePath),
                        if (q.explanation.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          const Divider(),
                          const SizedBox(height: 6),
                          Text(
                            'Explanation:',
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 4),
                          MarkdownView(data: q.explanation, imageBasePath: _imageBasePath),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            );
          }),
          const SizedBox(height: 20),
          FilledButton(
            key: AppKeys.testFinishButton,
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Back to Book'),
          ),
        ],
      ),
    );
  }
}
