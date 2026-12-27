import '../../../domain/services/package_service.dart';
import '../../../l10n/l10n.dart';

/// Use the validator's machine-readable path. Its English diagnostic can
/// contain learner content or local paths and belongs outside the UI.
String importFeedback(AppLocalizations strings, ImportResult result) {
  if (result.isSuccess) return strings.importedSuccess(result.packageName);
  if (result.isDuplicate) return strings.alreadyInLibrary(result.packageName);
  if (result.isCancelled) return '';
  final field = result.issues.firstOrNull?.path;
  final reason = switch (result.failure) {
    ImportFailure.type => strings.packageTypeError,
    ImportFailure.size => strings.packageSizeError,
    ImportFailure.read => strings.packageReadError,
    ImportFailure.archive when field == null => strings.packageArchiveError,
    ImportFailure.archive when field == '' => strings.packageEmptyError,
    ImportFailure.archive when field != null =>
      field.endsWith('.answer') || field.contains('.answer[')
          ? strings.packageAnswerError(field)
          : strings.packageFieldError(field),
    _ => strings.libraryWriteError,
  };
  final detail = strings.importFailed(reason);
  return result.sourceName == null ? detail : '${result.sourceName}\n$detail';
}
