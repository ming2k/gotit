import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/config/app_environment.dart';
import '../../core/constants/app_keys.dart';
import '../../core/state/library_state.dart';
import '../../domain/services/package_service.dart';
import '../../l10n/l10n.dart';

typedef _Step = ({String label, double? progress, bool canCancel});

class LibraryProgress {
  LibraryProgress(String label, bool canCancel)
    : _step = ValueNotifier((
        label: label,
        progress: null,
        canCancel: canCancel,
      ));

  final ValueNotifier<_Step> _step;
  bool _cancelled = false;
  bool get cancelled => _cancelled;

  void update(String label, double? progress, {bool canCancel = false}) {
    _step.value = (label: label, progress: progress, canCancel: canCancel);
  }

  void _cancel(String label) {
    if (!_step.value.canCancel) return;
    _cancelled = true;
    update(label, null);
  }
}

/// A root route also blocks tab changes, back gestures and app bar actions.
/// Remove this exact route on completion, even when the caller is disposed.
Future<T?> runLibraryTask<T>(
  BuildContext context,
  String label,
  Future<T> Function(LibraryProgress) action, {
  bool canCancel = false,
}) {
  final navigator = Navigator.of(context, rootNavigator: true);
  final library = context.read<LibraryState>();
  return library.run(() async {
    final status = LibraryProgress(label, canCancel);
    final route = DialogRoute<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => PopScope(
        canPop: false,
        child: ValueListenableBuilder(
          valueListenable: status._step,
          builder: (context, step, _) => AlertDialog(
            key: AppKeys.libraryProgress,
            scrollable: true,
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Semantics(liveRegion: true, child: Text(step.label)),
                const SizedBox(height: 16),
                LinearProgressIndicator(value: step.progress),
              ],
            ),
            actions: [
              if (step.canCancel)
                TextButton(
                  key: AppKeys.libraryCancel,
                  onPressed: () =>
                      status._cancel(context.l10n.cancellingOperation),
                  child: Text(context.l10n.cancel),
                ),
            ],
          ),
        ),
      ),
    );
    unawaited(navigator.push(route));
    try {
      return await action(status);
    } finally {
      if (navigator.mounted && route.isActive) navigator.removeRoute(route);
      status._step.dispose();
    }
  });
}

String importPhaseLabel(AppLocalizations l10n, ImportPhase phase) =>
    switch (phase) {
      ImportPhase.readingFile => l10n.readingPackage,
      ImportPhase.verifying => l10n.verifyingPackage,
      ImportPhase.saving => l10n.savingQuestions,
      ImportPhase.complete => l10n.importComplete,
    };

Future<void> loadDemoBanks(BuildContext context, DemoSeedPort seeder) async {
  final l10n = context.l10n;
  final messenger = ScaffoldMessenger.of(context);
  final count = await runLibraryTask(
    context,
    l10n.preparingDemo,
    (status) => seeder.seedDemoPackages(
      onProgress: (phase, value) =>
          status.update(importPhaseLabel(l10n, phase), value),
    ),
  );
  if (count != null && messenger.mounted) {
    messenger.showSnackBar(SnackBar(content: Text(l10n.demoLoaded(count))));
  }
}
