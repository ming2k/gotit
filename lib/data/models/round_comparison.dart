import 'practice_round.dart';

/// Only completed attempts at the same questions can be compared. Match by
/// identity, so changing the order never changes the grade transitions.
final class RoundComparison {
  const RoundComparison._(
    this.bothCorrect,
    this.corrected,
    this.regressed,
    this.bothWrong,
  );

  final List<int> bothCorrect;
  final List<int> corrected;
  final List<int> regressed;
  final List<int> bothWrong;

  static RoundComparison? between(RoundPaper earlier, RoundPaper later) {
    final a = earlier.round;
    final b = later.round;
    if (!a.isCompleted ||
        !b.isCompleted ||
        a.id == b.id ||
        a.bookId != b.bookId ||
        a.scope != b.scope ||
        a.selectedOrigin != b.selectedOrigin ||
        earlier.questionIds.length != later.questionIds.length ||
        !earlier.questionIds.toSet().containsAll(later.questionIds)) {
      return null;
    }
    final bothCorrect = <int>[],
        corrected = <int>[],
        regressed = <int>[],
        bothWrong = <int>[];
    for (final id in later.questionIds) {
      final old = earlier.answers[id];
      final current = later.answers[id];
      if (old == null || current == null) return null;
      switch ((old.isCorrect, current.isCorrect)) {
        case (true, true):
          bothCorrect.add(id);
        case (false, true):
          corrected.add(id);
        case (true, false):
          regressed.add(id);
        case (false, false):
          bothWrong.add(id);
        case (null, null):
          continue;
        default:
          return null;
      }
    }
    if (bothCorrect.isEmpty &&
        bothWrong.isEmpty &&
        corrected.isEmpty &&
        regressed.isEmpty) {
      return null;
    }
    return RoundComparison._(
      List.unmodifiable(bothCorrect),
      List.unmodifiable(corrected),
      List.unmodifiable(regressed),
      List.unmodifiable(bothWrong),
    );
  }
}
