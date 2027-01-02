import 'package:ezp/ezp.dart';
import 'package:flutter/foundation.dart';

import '../../../data/database/app_database.dart';
import '../../../data/models/book.dart';
import '../../../data/models/chapter_range.dart';
import '../../../data/models/node.dart';
import '../../../data/models/practice_progress.dart';
import '../../../data/models/practice_round.dart';
import '../../../data/models/practice_scope.dart';
import '../../../data/models/question.dart';
import '../../../data/models/round_comparison.dart';
import '../../../data/models/user_answer.dart';
import '../../../data/repositories/book_repository.dart';
import '../../../data/repositories/node_repository.dart';
import '../../../data/repositories/practice_round_repository.dart';
import '../../../data/repositories/question_repository.dart';
import '../../../data/repositories/review_repository.dart';
import '../../../data/repositories/study_session_repository.dart';
import '../../../data/repositories/user_answer_repository.dart';
import '../../../domain/services/package_service.dart';

/// The paper owns its answers, position and drafts. Its comparison baseline
/// comes from earlier effective answers and survives same-round resets.
class PracticeSessionController extends ChangeNotifier {
  PracticeSessionController({
    required this.bookId,
    required this.mode,
    required AppDatabase database,
    required this._packages,
    this.onDraftFailure,
  }) : _books = BookRepository(database),
       _nodes = NodeRepository(database),
       _questions = QuestionRepository(database),
       _review = ReviewRepository(database),
       _rounds = PracticeRoundRepository(database),
       _answers = UserAnswerRepository(database);

  final int bookId;
  final String mode;
  final VoidCallback? onDraftFailure;
  final BookRepository _books;
  final NodeRepository _nodes;
  final QuestionRepository _questions;
  final ReviewRepository _review;
  final PracticeRoundRepository _rounds;
  final UserAnswerRepository _answers;
  final PackageService _packages;

  final _drafts = <int, List<String>>{};
  final _resets = <int, int>{};
  final _writing = <int>{};
  final _starring = <int>{};
  final _saved = <int, UserAnswer>{};
  final _previous = <int, UserAnswer>{};

  // Session feedback follows submission order. Reopening a paper starts a
  // fresh streak, even when there are grades saved from a previous visit.
  final _gradedThisVisit = <int>[];
  int _streak = 0;
  int get streak => _streak;
  Set<int> _stars = {};
  Future<void>? _draftWrites;
  bool _disposed = false;
  bool _readOnly = false;

  Book? _book;
  Book? get book => _book;
  String? _imageBasePath;
  String? get imageBasePath => _imageBasePath;
  List<Question> _paper = const [];
  List<Question> get questions => _paper;
  List<Node> _chapters = const [];
  List<Node> get nodes => _chapters;
  List<ChapterRange> _chapterRanges = const [];
  List<ChapterRange> get chapterRanges => _chapterRanges;
  int _index = 0;
  int get index => _index;
  Question get current => _paper[_index];

  /// Metadata as loaded. Mutable progress and position come from this controller.
  PracticeRound? _round;
  PracticeRound? get round => _round;

  // Opening a round commits its paper before the question bodies are decoded.
  // A retry after a read error must finish loading that same paper.
  int? _pendingRoundId;
  int? get pendingRoundId => _pendingRoundId;

  bool get isPreview => mode == StudySessionRepository.modePreview || _readOnly;
  bool get isSaving => _writing.isNotEmpty || _starring.isNotEmpty;
  bool get roundComplete =>
      !isPreview && _paper.isNotEmpty && _saved.length == _paper.length;
  int get studiedCount => _saved.length;
  PracticeProgress get roundProgress =>
      PracticeProgress.fromStatuses(_saved.keys.map(_statusOf));
  bool busy(Question q) => _writing.contains(q.id);
  bool starred(Question q) => _stars.contains(q.id);
  int resetCount(Question q) => _resets[q.id] ?? 0;
  UserAnswer? answer(Question q) => _saved[q.id];
  UserAnswer? previous(Question q) =>
      answer(q) == null ? null : _previous[q.id];
  List<String> responses(Question q) =>
      answer(q)?.responses ?? _drafts[q.id] ?? const [];

  /// Search peeks use the same visibility rules as the active paper, including
  /// unanswered questions with older grades and historical previews.
  Map<int, UserAnswer> get visibleAnswers => Map.unmodifiable(_saved);

  Future<List<AnswerAttempt>> history(Question q) => isPreview && _round == null
      ? _rounds.history(q.id)
      : Future.value(const []);

  /// A percent comparison needs the same completed, graded questions. When
  /// the papers differ, only compare each answer to its own previous result.
  Future<({int corrected, int regressed, int? before})?> changes() async {
    if (!roundComplete) return null;
    final later = await _rounds.read(_round!.id);
    final earlier = await _rounds.comparisonBase(later.round);
    if (earlier != null) {
      final result = RoundComparison.between(earlier, later);
      if (result != null) {
        return (
          corrected: result.corrected.length,
          regressed: result.regressed.length,
          before: earlier.round.progress.accuracy,
        );
      }
    }
    var corrected = 0;
    var regressed = 0;
    var compared = false;
    for (final entry in later.answers.entries) {
      final before = later.previous[entry.key]?.isCorrect;
      final after = entry.value.isCorrect;
      if (before == null || after == null) continue;
      compared = true;
      if (after && !before) corrected++;
      if (!after && before) regressed++;
    }
    return compared
        ? (corrected: corrected, regressed: regressed, before: null)
        : null;
  }

  Future<List<Question>> _ordered(List<int> ids) async {
    if (ids.isEmpty) return const [];
    final byId = {
      for (final q in await _questions.getQuestionsByIds(ids)) q.id: q,
    };
    return [for (final id in ids.toSet()) ?byId[id]];
  }

  Future<List<Question>> _liveQuestions(PracticeScope scope) => switch (scope) {
    BookScope() => _questions.getQuestions(bookId),
    ChapterScope(:final nodeId) => _questions.getQuestionsByNode(nodeId),
    ReviewScope(set: ReviewSet.mistakes) => _review.getEverWrongQuestions(
      bookId,
    ),
    ReviewScope(:final set) => _review.getQuestions(bookId, set),
    QuestionIdsScope(:final questionIds) => _ordered(questionIds),
  };

  Future<void> load(
    PracticeScope scope, {
    int? roundId,
    bool fresh = false,
    int? parentRoundId,
    SelectedOrigin? selectedOrigin,
    List<int>? questionIds,
  }) async {
    await _draftWrites;
    _book = await _books.getBookById(bookId);
    if (_book == null || _disposed) return;
    final preview = mode == StudySessionRepository.modePreview;
    final live = preview && roundId == null;
    final (path, chapters, stars) = await (
      _packages.getPackageImagePath(_book!.contentHash),
      _nodes.getNodes(bookId),
      _review.getStarredIds(bookId),
    ).wait;
    if (_disposed) return;
    final RoundPaper? paper = preview
        ? roundId == null
              ? null
              : await _rounds.read(roundId)
        : await _rounds.open(
            bookId,
            scope,
            roundId: roundId,
            fresh: fresh,
            parentRoundId: parentRoundId,
            selectedOrigin: selectedOrigin,
            questionIds: questionIds,
          );
    if (paper != null && paper.round.bookId != bookId) {
      throw StateError('Round belongs to another question bank');
    }
    _pendingRoundId = paper?.round.id;
    final items = live
        ? await _liveQuestions(scope)
        : await _ordered(paper?.questionIds ?? const []);
    final questions = [
      for (final q in items)
        if (q.bookId == bookId && q.isAnswerable) q,
    ];
    if (paper != null && questions.length != paper.round.totalQuestions) {
      throw StateError('A saved round has an incomplete paper');
    }
    final saved = live
        ? await _answers.getLatestAnswers(bookId)
        : paper?.answers ?? const <int, UserAnswer>{};
    if (_disposed) return;
    _imageBasePath = path;
    _chapters = chapters;
    _paper = questions;
    _round = paper?.round;
    _readOnly = paper != null && !paper.round.isActive;
    _chapterRanges =
        (_round?.scope ?? scope) is BookScope && (!isPreview || live)
        ? chapterRangesFor(chapters, questions)
        : const [];
    _index = isPreview ? 0 : _round?.currentIndex ?? 0;
    _stars = stars;
    _saved
      ..clear()
      ..addAll({for (final q in _paper) q.id: ?saved[q.id]});
    _previous
      ..clear()
      ..addAll(paper?.previous ?? const {});
    _gradedThisVisit.clear();
    _streak = 0;
    _drafts.clear();
    if (!isPreview && paper != null) _drafts.addAll(paper.drafts);
    _resets.clear();
    _pendingRoundId = null;
  }

  Future<void> savePosition() async {
    final round = _round;
    if (round == null || isPreview || roundComplete) return;
    await _rounds.savePosition(round.id, _index);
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
    final roundId = _round!.id;
    final draft = List<String>.unmodifiable(keys);
    if (keys.isEmpty) {
      _drafts.remove(q.id);
    } else {
      _drafts[q.id] = draft;
    }
    // Keep typing synchronous. Coalesce superseded keystrokes and serialize
    // remaining saves so a slow draft cannot undo a later submit or reset.
    late final Future<void> pending;
    pending = (_draftWrites ?? Future<void>.value())
        .then((_) async {
          if (draft.isEmpty
              ? _drafts.containsKey(q.id)
              : !identical(draft, _drafts[q.id])) {
            return;
          }
          try {
            await _rounds.saveDraft(roundId, q.id, draft);
          } catch (_) {
            if (!_disposed) onDraftFailure?.call();
          }
        })
        .whenComplete(() {
          if (identical(_draftWrites, pending)) _draftWrites = null;
        });
    _draftWrites = pending;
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
      await _draftWrites;
      final previous = await _rounds.submit(_round!.id, value);
      if (previous == null) {
        _previous.remove(q.id);
      } else {
        _previous[q.id] = previous;
      }
      _saved[q.id] = value;
      _drafts.remove(q.id);
      if (correct != null) {
        _gradedThisVisit.add(q.id);
        _streak = correct ? _streak + 1 : 0;
      }
      final recovered = previous?.isCorrect == false && correct == true;
      return (correct: correct, recovered: recovered);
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
      await _draftWrites;
      await _rounds.reset(_round!.id, q.id);
      _saved.remove(q.id);
      _drafts.remove(q.id);
      _resets[q.id] = resetCount(q) + 1;
      // A reset can remove any grade, including the miss that broke a streak.
      if (_gradedThisVisit.remove(q.id)) {
        _streak = _gradedThisVisit.reversed
            .takeWhile((id) => _saved[id]!.isCorrect == true)
            .length;
      }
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

  /// Retry the misses from this exact round, preserving paper order and the
  /// original grades. The child round can be resumed independently.
  Future<QuestionIdsScope?> retryMistakes() async {
    if (!roundComplete || isSaving) return null;
    final mistakes = [
      for (final q in _paper)
        if (answer(q)?.isCorrect == false) q.id,
    ];
    if (mistakes.isEmpty) return null;
    final scope = QuestionIdsScope(mistakes);
    await load(
      scope,
      parentRoundId: _round!.id,
      selectedOrigin: SelectedOrigin.retry,
    );
    return scope;
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
