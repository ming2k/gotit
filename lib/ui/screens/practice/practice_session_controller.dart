import 'package:ezp/ezp.dart';
import 'package:flutter/foundation.dart';

import '../../../data/database/app_database.dart';
import '../../../data/models/book.dart';
import '../../../data/models/node.dart';
import '../../../data/models/practice_progress.dart';
import '../../../data/models/practice_scope.dart';
import '../../../data/models/question.dart';
import '../../../data/models/study_session.dart';
import '../../../data/models/user_answer.dart';
import '../../../data/repositories/book_repository.dart';
import '../../../data/repositories/node_repository.dart';
import '../../../data/repositories/question_repository.dart';
import '../../../data/repositories/review_repository.dart';
import '../../../data/repositories/study_session_repository.dart';
import '../../../data/repositories/user_answer_repository.dart';
import '../../../domain/services/package_service.dart';

/// One open practice route. Drafts survive page eviction and chapter changes
/// but never enter answer history, review membership or accuracy statistics.
class PracticeSessionController extends ChangeNotifier {
  PracticeSessionController({
    required this.bookId,
    required this.mode,
    required AppDatabase database,
    required this._packages,
  }) : _books = BookRepository(database),
       _nodes = NodeRepository(database),
       _questions = QuestionRepository(database),
       _review = ReviewRepository(database),
       _sessions = StudySessionRepository(database),
       _answers = UserAnswerRepository(database);

  final int bookId;
  final String mode;
  final BookRepository _books;
  final NodeRepository _nodes;
  final QuestionRepository _questions;
  final ReviewRepository _review;
  final StudySessionRepository _sessions;
  final UserAnswerRepository _answers;
  final PackageService _packages;
  final _drafts = <int, List<String>>{};
  final _retries = <int>{};
  final _resets = <int, int>{};
  final _writing = <int>{};
  final _starring = <int>{};
  final _submitted = <int>{};
  Map<int, UserAnswer> _saved = {};
  Set<int> _stars = {};
  int? _sessionId;
  bool _disposed = false;

  Book? _book;
  Book? get book => _book;
  String? _imageBasePath;
  String? get imageBasePath => _imageBasePath;
  List<Question> _paper = const [];
  List<Question> get questions => _paper;
  List<Node> _chapters = const [];
  List<Node> get nodes => _chapters;
  int _index = 0;
  int get index => _index;
  Question get current => _paper[_index];
  bool get isPreview => mode == StudySessionRepository.modePreview;
  bool get isSaving => _writing.isNotEmpty || _starring.isNotEmpty;
  bool get roundComplete =>
      _submitted.isNotEmpty && _saved.length == _paper.length;
  PracticeProgress get roundProgress =>
      PracticeProgress.fromStatuses(_submitted.map(_statusOf));
  bool busy(Question q) => _writing.contains(q.id);
  bool starred(Question q) => _stars.contains(q.id);
  int resetCount(Question q) => _resets[q.id] ?? 0;
  UserAnswer? answer(Question q) => _saved[q.id];
  List<String> responses(Question q) =>
      answer(q)?.responses ?? _drafts[q.id] ?? const [];

  Future<List<Question>> _ordered(List<int> ids) async {
    if (ids.isEmpty) return const [];
    final byId = {
      for (final q in await _questions.getQuestionsByIds(ids)) q.id: q,
    };
    return [for (final id in ids.toSet()) ?byId[id]];
  }

  Future<void> load(PracticeScope scope) async {
    _book = await _books.getBookById(bookId);
    if (_book == null || _disposed) return;
    final resumable = !isPreview && scope.isResumable;
    final (path, chapters, items, saved, stars, session) = await (
      _packages.getPackageImagePath(_book!.contentHash),
      _nodes.getNodes(bookId),
      switch (scope) {
        BookScope() => _questions.getQuestions(bookId),
        ChapterScope(:final nodeId) => _questions.getQuestionsByNode(nodeId),
        ReviewScope(:final set) => _review.getQuestions(bookId, set),
        QuestionIdsScope(:final questionIds) => _ordered(questionIds),
      },
      _answers.getUserAnswers(bookId),
      _review.getStarredIds(bookId),
      resumable
          ? _sessions.findActive(bookId, mode, nodeId: scope.nodeId)
          : Future<StudySession?>.value(),
    ).wait;
    if (_disposed) return;
    _imageBasePath = path;
    _chapters = chapters;
    _paper = items.where((q) => q.bookId == bookId && q.isAnswerable).toList();
    // Only the questions in this scope participate in completion.
    _saved = {for (final q in _paper) q.id: ?saved[q.id]};
    _stars = stars;
    _index = 0;
    _sessionId = null;
    _submitted.clear();
    if (!resumable || _paper.isEmpty) return;
    if (session != null && session.totalQuestions == _paper.length) {
      _sessionId = session.id;
      _index = session.currentIndex.clamp(0, _paper.length - 1);
      await savePosition();
    } else {
      final now = DateTime.now().millisecondsSinceEpoch;
      _sessionId = await _sessions.saveSession(
        StudySession(
          bookId: bookId,
          mode: mode,
          totalQuestions: _paper.length,
          currentIndex: 0,
          startTime: now,
          lastActiveTime: now,
          nodeId: scope.nodeId,
          isActive: true,
        ),
      );
    }
  }

  Future<void> savePosition() async {
    final id = _sessionId;
    if (id != null) {
      await _sessions.updatePracticePosition(id, _index, _paper.length);
    }
  }

  Future<void> changePage(int index) {
    if (index < 0 || index >= _paper.length) return Future.value();
    _index = index;
    notifyListeners();
    return savePosition();
  }

  bool _canEdit(Question q) =>
      !isPreview && q == current && !busy(q) && answer(q) == null;

  void edit(Question q, List<String> keys) {
    if (!_canEdit(q)) return;
    if (!q.isMultiSelect &&
        q.questionType != QuestionType.fillBlank &&
        q.questionType != QuestionType.cloze) {
      return;
    }
    if (keys.isEmpty) {
      _drafts.remove(q.id);
    } else {
      _drafts[q.id] = List.unmodifiable(keys);
    }
    notifyListeners();
  }

  /// Publish a grade only after SQLite accepts the answer. An unsuccessful
  /// write leaves the editable draft and retry state intact.
  Future<({bool? correct, bool recovered})?> submit(
    Question q,
    List<String> responses,
  ) async {
    if (!_canEdit(q)) return null;
    final flashcard = q.questionType == QuestionType.flashcard;
    if (!flashcard && responses.isEmpty) return null;
    final correct = flashcard ? null : q.isCorrectResponse(responses);
    final value = UserAnswer(
      questionId: q.id,
      bookId: bookId,
      responses: List.unmodifiable(responses),
      isCorrect: correct,
      answeredAt: DateTime.now().millisecondsSinceEpoch,
    );
    _writing.add(q.id);
    notifyListeners();
    try {
      await _answers.saveUserAnswer(bookId, q.id, value);
      _saved[q.id] = value;
      _submitted.add(q.id);
      _drafts.remove(q.id);
      final retry = _retries.remove(q.id);
      return (correct: correct, recovered: retry && correct == true);
    } finally {
      _writing.remove(q.id);
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> reset() async {
    final q = current;
    if (isPreview || busy(q)) return;
    _writing.add(q.id);
    notifyListeners();
    try {
      if (answer(q) != null) {
        await _answers.clearAnswer(q.id);
        if (_saved.remove(q.id)?.isCorrect == false) _retries.add(q.id);
        _submitted.remove(q.id);
      }
      _drafts.remove(q.id);
      _resets[q.id] = resetCount(q) + 1;
    } finally {
      _writing.remove(q.id);
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> toggleStar() async {
    final q = current;
    if (!_starring.add(q.id)) return;
    notifyListeners();
    final adding = !starred(q);
    try {
      await _review.setStarred(bookId, q.id, adding);
      if (adding) {
        _stars.add(q.id);
      } else {
        _stars.remove(q.id);
      }
    } finally {
      _starring.remove(q.id);
      if (!_disposed) notifyListeners();
    }
  }

  QuestionStatus status(int index) {
    if (index < 0 || index >= _paper.length) return QuestionStatus.unanswered;
    return _statusOf(_paper[index].id);
  }

  QuestionStatus _statusOf(int id) {
    final answer = _saved[id];
    if (answer == null) return QuestionStatus.unanswered;
    return switch (answer.isCorrect) {
      true => QuestionStatus.correct,
      false => QuestionStatus.wrong,
      null => QuestionStatus.viewed,
    };
  }

  /// Narrow the current paper in its original order. Hiding the old grade
  /// here keeps the persisted mistake until a replacement answer succeeds.
  /// The new round must never move the source book or chapter's bookmark.
  QuestionIdsScope? retryMistakes() {
    if (!roundComplete || isSaving) return null;
    final mistakes = [
      for (final q in _paper)
        if (_submitted.contains(q.id) && answer(q)?.isCorrect == false) q,
    ];
    if (mistakes.isEmpty) return null;
    _paper = mistakes;
    _index = 0;
    _sessionId = null;
    _submitted.clear();
    _saved.clear();
    for (final q in mistakes) {
      _retries.add(q.id);
      _resets[q.id] = resetCount(q) + 1;
    }
    notifyListeners();
    return QuestionIdsScope([for (final q in mistakes) q.id]);
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
