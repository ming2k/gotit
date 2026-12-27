import 'dart:collection';

import '../../../data/database/app_database.dart';
import '../../../data/models/question.dart';
import '../../../data/models/study_session.dart';
import '../../../data/models/test_snapshot.dart';
import '../../../data/models/user_answer.dart';
import '../../../data/repositories/question_repository.dart';
import '../../../data/repositories/study_session_repository.dart';

/// A single exam, independent of the daily practice answer store. Only new
/// attempts sample live questions. A resume always uses the frozen paper.
final class TestAttempt {
  TestAttempt._(
    this._sessions,
    this._bookId,
    this._id,
    this.questions, {
    this._index = 0,
    this._initialSeconds = 0,
  });

  final StudySessionRepository _sessions;
  final int _bookId;
  final int _id;
  final List<Question> questions;
  final _answers = <int, UserAnswer>{};
  late final answers = UnmodifiableMapView(_answers);
  int _index;
  int get index => _index;
  final int _initialSeconds;
  final _clock = Stopwatch();
  int get elapsedSeconds => _initialSeconds + _clock.elapsed.inSeconds;

  void resumeClock() => _clock.start();
  void pauseClock() => _clock.stop();

  static Future<TestAttempt?> start(
    AppDatabase database, {
    required int bookId,
    required String? nodeId,
    required int count,
  }) async {
    final sessions = StudySessionRepository(database);
    final paper = await QuestionRepository(database)
        .drawTestPaper(bookId, nodeId: nodeId, count: count);
    if (paper.isEmpty) return null;
    final now = DateTime.now().millisecondsSinceEpoch;
    final id = await sessions.saveSession(
      StudySession(
        bookId: bookId,
        mode: StudySessionRepository.modeTest,
        startTime: now,
        lastActiveTime: now,
        totalQuestions: paper.length,
        nodeId: nodeId,
      ),
      paper: paper,
    );
    return TestAttempt._(sessions, bookId, id, List.unmodifiable(paper));
  }

  static Future<TestAttempt> resume(
    AppDatabase database, {
    required int bookId,
    required String? nodeId,
    required int sessionId,
  }) async {
    final sessions = StudySessionRepository(database);
    final session = await sessions.findActive(
      bookId,
      StudySessionRepository.modeTest,
      nodeId: nodeId,
    );
    if (session == null || session.id != sessionId || session.isCompleted) {
      throw StateError('Test session is no longer active');
    }
    final entries = TestSnapshot.decode(session.answersJson);
    final paper = await sessions.getTestQuestions(session.id);
    if (entries.isEmpty ||
        entries.length != session.totalQuestions ||
        paper.length != entries.length ||
        session.currentIndex < 0 ||
        session.currentIndex >= entries.length ||
        session.elapsedSeconds < 0) {
      throw StateError('Incomplete test paper');
    }
    // The history reader can show placeholders. A writable draft must have
    // exactly one original question for every position and no phantom grades.
    final ordered = <Question>[];
    for (final entry in entries) {
      final q = paper.remove(entry.questionId);
      if (q == null ||
          q.id != entry.questionId ||
          q.bookId != bookId ||
          entry.isAnswered != entry.responses.any((v) => v.trim().isNotEmpty)) {
        throw StateError('Inconsistent test snapshot');
      }
      ordered.add(q);
    }
    final attempt = TestAttempt._(
      sessions,
      bookId,
      session.id,
      List.unmodifiable(ordered),
      index: session.currentIndex,
      initialSeconds: session.elapsedSeconds,
    );
    // Only the frozen paper and responses are authoritative for a draft.
    // Completed history keeps the original grade, even if grading evolves.
    for (final (i, entry) in entries.indexed) {
      if (entry.isAnswered) {
        attempt._record(ordered[i], entry.responses, session.lastActiveTime);
      }
    }
    return attempt;
  }

  void goTo(int index) {
    RangeError.checkValidIndex(index, questions);
    _index = index;
  }

  void edit(List<String> responses) => _record(
    questions[index],
    responses,
    DateTime.now().millisecondsSinceEpoch,
  );

  void _record(Question question, List<String> responses, int answeredAt) {
    if (responses.every((value) => value.trim().isEmpty)) {
      _answers.remove(question.id);
      return;
    }
    _answers[question.id] = UserAnswer(
      questionId: question.id,
      bookId: _bookId,
      responses: List.unmodifiable(responses),
      isCorrect: question.isCorrectResponse(responses),
      answeredAt: answeredAt,
    );
  }

  Future<void> _pending = Future.value();

  /// Capture now, persist in input order. Return errors to this write's caller
  /// while allowing the next snapshot to retry the complete answer set.
  Future<void> save({bool submit = false}) {
    final responses = Map.of(_answers);
    final position = _index;
    final seconds = elapsedSeconds;
    final write = _pending.then(
      (_) => _sessions.saveTestSnapshot(
        sessionId: _id,
        bookId: _bookId,
        answers: responses,
        currentIndex: position,
        elapsedSeconds: seconds,
        submit: submit,
      ),
    );
    _pending = write.catchError((Object _) {});
    return write;
  }
}
