/// A single, precise problem found while validating an `.ezp` package.
///
/// [path] is a JSON-pointer-style location such as
/// `nodes[0].children[1].questions[2].answer`, so authors can locate the defect
/// without guesswork.
class ImportIssue {
  final String path;
  final String message;

  const ImportIssue(this.path, this.message);

  @override
  String toString() => path.isEmpty ? message : '$path: $message';
}

/// Thrown when a package fails structural validation. Carries *every* issue
/// found (not just the first) so authors can fix the whole file in one pass.
class PackageFormatException implements Exception {
  final List<ImportIssue> issues;

  const PackageFormatException(this.issues);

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
