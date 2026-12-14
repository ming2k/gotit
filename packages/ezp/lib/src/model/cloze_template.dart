/// Canonical cloze markup: blanks are written inline as `{{answer}}`.
///
/// The blank text *is* the correct answer — there is no separate answer list,
/// so a mismatch between the visible text and the answer set is structurally
/// impossible.
final class ClozeTemplate {
  /// Text fragments around the blanks. Length is always `answers.length + 1`.
  final List<String> segments;

  /// Correct answers, in document order.
  final List<String> answers;

  /// Creates a template from pre-split parts.
  const ClozeTemplate({required this.segments, required this.answers});

  static final RegExp _marker = RegExp(r'\{\{(.*?)\}\}');

  /// Splits [content] at every `{{answer}}` marker.
  static ClozeTemplate parse(String content) {
    final segments = <String>[];
    final answers = <String>[];
    var last = 0;
    for (final match in _marker.allMatches(content)) {
      segments.add(content.substring(last, match.start));
      answers.add(match.group(1)!.trim());
      last = match.end;
    }
    segments.add(content.substring(last));
    return ClozeTemplate(segments: segments, answers: answers);
  }

  /// Number of `{{` openers — compared against [answers] length to detect
  /// unbalanced markers.
  static int openMarkerCount(String content) => '{{'.allMatches(content).length;

  /// Number of blanks.
  int get blankCount => answers.length;

  /// Whether there is at least one blank and none is empty.
  bool get isDefined =>
      answers.isNotEmpty && answers.every((a) => a.isNotEmpty);

  /// The stem with every blank rendered as a neutral placeholder, safe to show
  /// to the reader without leaking the answers.
  String get stemMarkdown => segments.join('______');
}
