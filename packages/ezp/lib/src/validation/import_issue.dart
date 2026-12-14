/// A single, precise problem found while validating an `.ezp` package.
///
/// [path] is a JSON-pointer-style location such as
/// `nodes[0].children[1].questions[2].answer`, so authors can locate the defect
/// without guesswork.
final class ImportIssue {
  /// Location of the defect; empty for package-level problems.
  final String path;

  /// Human-readable description of the defect.
  final String message;

  /// Creates an issue at [path].
  const ImportIssue(this.path, this.message);

  /// Machine-readable form used by `ezp validate --format=json`.
  Map<String, String> toJson() => {'path': path, 'message': message};

  @override
  bool operator ==(Object other) =>
      other is ImportIssue && other.path == path && other.message == message;

  @override
  int get hashCode => Object.hash(path, message);

  @override
  String toString() => path.isEmpty ? message : '$path: $message';
}

/// Thrown when a package fails structural validation. Carries *every* issue
/// found (not just the first) so authors can fix the whole file in one pass.
final class PackageFormatException implements Exception {
  /// Every issue found, in document order.
  final List<ImportIssue> issues;

  /// Creates an exception carrying [issues].
  const PackageFormatException(this.issues);

  /// Multi-line human-readable report.
  String get summary {
    if (issues.length == 1) return 'Package format error: ${issues.first}';
    final buffer = StringBuffer(
      'Package format error (${issues.length} issues):',
    );
    for (final issue in issues) {
      buffer.write('\n  - $issue');
    }
    return buffer.toString();
  }

  @override
  String toString() => summary;
}
