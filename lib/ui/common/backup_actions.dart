import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/constants/app_keys.dart';
import '../../core/state/library_state.dart';
import '../../data/models/book.dart';
import '../../domain/services/backup_service.dart';
import '../../l10n/l10n.dart';
import '../../platform/app_services.dart';
import 'confirmation_dialog.dart';
import 'library_task.dart';

/// Both the empty library and Settings use the same picker, confirmation,
/// progress and invalidation sequence.
Future<void> restoreLibrary(BuildContext context) async {
  final services = context.read<AppServices>();
  final library = context.read<LibraryState>();
  final strings = context.l10n;
  final messenger = ScaffoldMessenger.of(context);
  try {
    final picked = await services.fileDialog.pickFile(
      extensions: const ['gotitbackup'],
      title: strings.selectBackup,
    );
    if (picked == null || !context.mounted) return;
    final result = await runLibraryTask(context, strings.validatingBackup, (
      status,
    ) async {
      final service = await BackupService.create(
        paths: services.paths,
        database: services.database,
      );
      return service.restoreFrom(
        picked,
        onProgress: _report(strings, status),
        confirmLibrary: () async {
          if (!context.mounted || status.cancelled) return false;
          return ConfirmationDialog.show(
            context: context,
            title: strings.restoreLibraryBackup,
            message: strings.restoreMessage,
            confirmText: strings.restoreBackupConfirm,
            isDestructive: true,
          );
        },
        confirmBank: (name, exists) async {
          if (!context.mounted || status.cancelled) return false;
          return ConfirmationDialog.show(
            context: context,
            title: exists ? strings.replaceBankTitle : strings.restoreBankTitle,
            message: exists
                ? strings.replaceBankMessage(name)
                : strings.restoreBankMessage(name),
            confirmText: exists
                ? strings.replaceBankConfirm
                : strings.restoreBackupConfirm,
            isDestructive: exists,
          );
        },
      );
    }, canCancel: true);
    if (result == null) return;
    try {
      if (!context.mounted) return;
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialog) => AlertDialog(
          scrollable: true,
          title: Text(strings.restoreComplete),
          content: Text(
            result.manifest.isSingleBank
                ? strings.bankRestored
                : strings.restoredSummary(
                    result.manifest.bookCount,
                    result.manifest.questionCount,
                  ),
          ),
          actions: [
            TextButton(
              key: AppKeys.libraryResultClose,
              onPressed: () => Navigator.pop(dialog),
              child: Text(strings.reload),
            ),
          ],
        ),
      );
    } finally {
      library.markDataReplaced();
    }
  } catch (error) {
    _showError(library, messenger, strings, error, restoring: true);
  }
}

Future<void> exportQuestionBank(BuildContext context, Book book) async {
  final strings = context.l10n;
  final confirmed = await ConfirmationDialog.show(
    context: context,
    title: strings.exportBank,
    message: strings.exportBankMessage(book.displayName),
    confirmText: strings.exportBankAction,
  );
  if (context.mounted && confirmed) await _export(context, book);
}

Future<void> exportLibrary(BuildContext context) => _export(context, null);

Future<void> _export(BuildContext context, Book? book) async {
  final services = context.read<AppServices>();
  final library = context.read<LibraryState>();
  final strings = context.l10n;
  final title = book == null ? strings.exportBackup : strings.exportBank;
  final messenger = ScaffoldMessenger.of(context);
  final box = context.findRenderObject() as RenderBox;
  final origin = box.localToGlobal(Offset.zero) & box.size;
  try {
    final stamp = DateTime.now().toUtc().toIso8601String().replaceAll(
      RegExp('[:.]'),
      '-',
    );
    final prefix = book == null
        ? 'GotIt'
        : 'GotIt-${String.fromCharCodes(book.displayName.runes.take(40)).replaceAll(RegExp(r'[\x00-\x1f<>:"/\\|?*]'), '_')}';
    final result = await runLibraryTask(context, strings.preparingBackup, (
      status,
    ) async {
      final destination = await services.fileDialog.saveFile(
        suggestedName: '$prefix-$stamp.gotitbackup',
        extensions: const ['gotitbackup'],
        title: title,
      );
      if (destination == null || status.cancelled) return null;
      final service = await BackupService.create(
        paths: services.paths,
        database: services.database,
      );
      return service.exportTo(
        destination,
        bookId: book?.id,
        onProgress: _report(strings, status),
      );
    }, canCancel: true);
    if (result == null || !context.mounted) return;
    final manifest = result.manifest;
    var message = manifest.isSingleBank
        ? strings.bankBackupCreated
        : strings.backupCreated(manifest.bookCount, manifest.questionCount);
    var retry = false;
    if (services.capabilities.shareSheet) {
      final shared = await services.share(
        ShareParams(
          files: [XFile(result.file.path, mimeType: 'application/zip')],
          subject: title,
          sharePositionOrigin: origin,
          text: manifest.isSingleBank
              ? strings.bankBackupShare
              : strings.backupShareText(
                  manifest.bookCount,
                  manifest.questionCount,
                ),
        ),
      );
      message = switch (shared.status) {
        ShareResultStatus.dismissed => strings.backupDismissed,
        ShareResultStatus.unavailable => strings.backupUnconfirmed,
        ShareResultStatus.success => strings.backupShared,
      };
      retry = shared.status != ShareResultStatus.success;
    }
    if (!context.mounted) return;
    messenger.showSnackBar(
      SnackBar(
        content: Text(message),
        action: retry
            ? SnackBarAction(
                key: AppKeys.backupRetry,
                label: strings.retry,
                onPressed: () {
                  if (context.mounted) _export(context, book);
                },
              )
            : null,
      ),
    );
  } catch (error) {
    _showError(library, messenger, strings, error, restoring: false);
  }
}

void _showError(
  LibraryState library,
  ScaffoldMessengerState messenger,
  AppLocalizations strings,
  Object error, {
  required bool restoring,
}) {
  final kind = error is BackupException ? error.kind : null;
  if (kind == BackupFailure.cancelled) return;
  if (kind == BackupFailure.recoveryRequired) {
    library.requireRecovery(error);
    return;
  }
  final message = switch (kind) {
    BackupFailure.invalidArchive => strings.backupInvalid,
    BackupFailure.missingAssets =>
      restoring ? strings.restoreMissingAssets : strings.exportMissingAssets,
    BackupFailure.inconsistentLibrary => strings.backupInconsistentLibrary,
    BackupFailure.unsupportedVersion => strings.backupUnsupported,
    BackupFailure.sizeLimit => strings.backupSizeError,
    _ => strings.backupStorageError,
  };
  if (messenger.mounted) {
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          restoring
              ? strings.restoreFailed(message)
              : strings.backupFailed(message),
        ),
      ),
    );
  }
}

void Function(BackupPhase, double?) _report(
  AppLocalizations strings,
  LibraryProgress status,
) => (phase, value) {
  if (status.cancelled) {
    throw const BackupException('Cancelled', kind: BackupFailure.cancelled);
  }
  final label = switch (phase) {
    BackupPhase.creatingSnapshot => strings.creatingSnapshot,
    BackupPhase.hashingSnapshot => strings.hashingSnapshot,
    BackupPhase.packingArchive => strings.packingArchive,
    BackupPhase.packingAssets => strings.packingAssets,
    BackupPhase.complete => strings.backupComplete,
    BackupPhase.readingArchive => strings.readingArchive,
    BackupPhase.validatingDatabase => strings.validatingDatabase,
    BackupPhase.installingBackup => strings.installingBackup,
    BackupPhase.restoreComplete => strings.restoreComplete,
  };
  status.update(
    label,
    value,
    canCancel:
        phase != BackupPhase.installingBackup &&
        phase != BackupPhase.restoreComplete &&
        phase != BackupPhase.complete,
  );
};
