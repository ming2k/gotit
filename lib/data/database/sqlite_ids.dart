/// Older Android SQLite builds accept at most 999 bound values. Deduplicate
/// before splitting so each matching row belongs to exactly one query.
Iterable<(String, List<int>)> sqliteIdBatches(
  Iterable<int> ids, {
  int reserved = 0,
}) sync* {
  const limit = 999;
  RangeError.checkValueInInterval(reserved, 0, limit - 1, 'reserved');
  final size = limit - reserved;
  final values = (ids is Set<int> ? ids : ids.toSet()).toList(growable: false);
  for (var i = 0; i < values.length; i += size) {
    final batch = values.sublist(i, (i + size).clamp(0, values.length));
    yield (List.filled(batch.length, '?').join(','), batch);
  }
}
