import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/constants/app_keys.dart';
import '../../core/state/library_state.dart';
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
    final confirmed = await ConfirmationDialog.show(
      context: context,
      title: strings.restoreLibraryBackup,
      message: strings.restoreMessage,
      confirmText: strings.restoreBackupConfirm,
      isDestructive: true,
    );
    if (!confirmed || !context.mounted) return;
    final result = await runLibraryTask(context, strings.validatingBackup, (
      status,
    ) async {
      final service = await BackupService.create(
        paths: services.paths,
        database: services.database,
      );
      return service.restoreFrom(picked, onProgress: _report(strings, status));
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
            strings.restoredSummary(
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

Future<void> exportLibrary(BuildContext context) async {
  final services = context.read<AppServices>();
  final library = context.read<LibraryState>();
  final strings = context.l10n;
  final messenger = ScaffoldMessenger.of(context);
  final box = context.findRenderObject() as RenderBox;
  final origin = box.localToGlobal(Offset.zero) & box.size;
  try {
    final stamp = DateTime.now().toUtc().toIso8601String().replaceAll(
      RegExp('[:.]'),
      '-',
    );
    final result = await runLibraryTask(context, strings.preparingBackup, (
      status,
    ) async {
      final destination = await services.fileDialog.saveFile(
        suggestedName: 'GotIt-$stamp.gotitbackup',
        extensions: const ['gotitbackup'],
        title: strings.exportBackup,
      );
      if (destination == null || status.cancelled) return null;
      final service = await BackupService.create(
        paths: services.paths,
        database: services.database,
      );
      return service.exportTo(
        destination,
        onProgress: _report(strings, status),
      );
    }, canCancel: true);
    if (result == null || !context.mounted) return;
    final manifest = result.manifest;
    var message = strings.backupCreated(
      manifest.bookCount,
      manifest.questionCount,
    );
    var retry = false;
    if (services.capabilities.shareSheet) {
      final shared = await services.share(
        ShareParams(
          files: [XFile(result.file.path, mimeType: 'application/zip')],
          subject: strings.exportBackup,
          sharePositionOrigin: origin,
          text: strings.backupShareText(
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
                label: strings.retry,
                onPressed: () {
                  if (context.mounted) exportLibrary(context);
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
