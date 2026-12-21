/// Normative constants of the `.ezp` package format, version [EzpSpec.version].
///
/// Every consumer (the validator, the archive reader and writer, the JSON
/// Schema, and the CLI) reads these values instead of repeating literals, so
/// the format has exactly one definition.
abstract final class EzpSpec {
  /// Value of the mandatory root `format` field.
  static const String formatName = 'ezp';

  /// The only `version` this implementation reads and writes.
  static const int version = 2;

  /// File extension of packaged archives, including the leading dot.
  static const String fileExtension = '.ezp';

  /// Name of the single manifest file at the archive root.
  static const String dataFileName = 'data.json';

  /// Content format assumed when a question or choice omits `format`.
  static const String defaultContentFormat = 'markdown';

  /// A visual slot in non-cloze stems. It has no grading semantics.
  static const String blankMarker = '{{blank}}';

  /// Deepest allowed nesting of `children` below a root node (root = depth 0).
  static const int maxNodeDepth = 10;

  /// Keys allowed on the root object.
  static const Set<String> rootKeys = {
    'format',
    'version',
    'name',
    'description',
    'nodes',
  };

  /// Keys allowed on a node object.
  static const Set<String> nodeKeys = {'title', 'questions', 'children'};

  /// Keys allowed on a question object (per-type rules narrow this further).
  static const Set<String> questionKeys = {
    'type',
    'content',
    'choices',
    'answer',
    'explanation',
    'front',
    'back',
    'format',
    'questions',
  };

  /// Keys allowed on a choice object.
  static const Set<String> choiceKeys = {'key', 'content', 'format'};
}

/// Resource ceilings applied while decoding an untrusted archive.
///
/// The defaults bound memory use and defeat zip bombs on a phone. Tests and
/// server-side tooling may pass tighter or looser limits.
final class EzpLimits {
  /// Largest accepted archive, compressed.
  final int maxArchiveBytes;

  /// Largest number of entries (files and directories) in the archive.
  final int maxEntries;

  /// Largest single entry, uncompressed.
  final int maxEntryBytes;

  /// Largest sum of all entries, uncompressed.
  final int maxTotalBytes;

  /// Creates limits; every value defaults to the production ceiling.
  const EzpLimits({
    this.maxArchiveBytes = 100 * 1024 * 1024,
    this.maxEntries = 5000,
    this.maxEntryBytes = 50 * 1024 * 1024,
    this.maxTotalBytes = 200 * 1024 * 1024,
  });
}
