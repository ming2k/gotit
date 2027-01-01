import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/constants/app_keys.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/app_theme.dart';
import '../../data/database/app_database.dart';
import '../../domain/services/backup_service.dart';
import '../../l10n/l10n.dart';

class StartupFailureApp extends StatelessWidget {
  final Object error;
  final Future<void> Function() onRetry;
  final Future<void> Function()? onContinueWithoutAi;
  final bool exposeErrorDetails;

  const StartupFailureApp({
    super.key,
    required this.error,
    required this.onRetry,
    this.onContinueWithoutAi,
    this.exposeErrorDetails = false,
  });

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: ThemeMode.system,
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: StartupFailureScreen(
        error: error,
        onRetry: onRetry,
        onContinueWithoutAi: onContinueWithoutAi,
        exposeErrorDetails: exposeErrorDetails,
      ),
    );
  }

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties
      ..add(StringProperty('errorType', error.runtimeType.toString()))
      ..add(
        FlagProperty(
          'exposeErrorDetails',
          value: exposeErrorDetails,
          ifTrue: 'exposes details',
        ),
      )
      ..add(
        ObjectFlagProperty<Future<void> Function()>.has(
          'onContinueWithoutAi',
          onContinueWithoutAi,
        ),
      );
  }
}

class StartupFailureScreen extends StatefulWidget {
  final Object error;
  final Future<void> Function() onRetry;
  final Future<void> Function()? onContinueWithoutAi;
  final bool exposeErrorDetails;

  const StartupFailureScreen({
    super.key,
    required this.error,
    required this.onRetry,
    this.onContinueWithoutAi,
    this.exposeErrorDetails = false,
  });

  @override
  State<StartupFailureScreen> createState() => _StartupFailureScreenState();

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties
      ..add(StringProperty('errorType', error.runtimeType.toString()))
      ..add(
        FlagProperty(
          'exposeErrorDetails',
          value: exposeErrorDetails,
          ifTrue: 'exposes details',
        ),
      )
      ..add(
        ObjectFlagProperty<Future<void> Function()>.has(
          'onContinueWithoutAi',
          onContinueWithoutAi,
        ),
      );
  }
}

class _StartupFailureScreenState extends State<StartupFailureScreen> {
  bool _retrying = false;

  Future<void> _runAction(Future<void> Function() action) async {
    if (_retrying) return;
    setState(() => _retrying = true);
    try {
      await action();
    } finally {
      // A second failed startup can reuse this screen and its State.
      if (mounted) setState(() => _retrying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Icon(
                      AppIcons.locked,
                      size: AppIconSize.failure,
                      color: theme.colorScheme.error,
                    ),
                    const SizedBox(height: 18),
                    Text(
                      context.l10n.startupTitle,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      switch (widget.error) {
                        DatabaseVersionTooNew() =>
                          context.l10n.startupUpdateRequired,
                        BackupException(kind: BackupFailure.recoveryRequired) ||
                        DatabaseRecoveryRequired() =>
                          context.l10n.startupRecoveryRequired,
                        final error when AppDatabase.isStorageFull(error) =>
                          context.l10n.startupStorageFull,
                        _ => context.l10n.startupMessage,
                      },
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        height: 1.45,
                      ),
                    ),
                    if (widget.exposeErrorDetails) ...[
                      const SizedBox(height: 14),
                      Text(
                        widget.error.toString(),
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.error,
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                    FilledButton(
                      key: AppKeys.startupRetryButton,
                      onPressed: _retrying
                          ? null
                          : () => _runAction(widget.onRetry),
                      child: _retrying
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(context.l10n.retry),
                    ),
                    if (widget.onContinueWithoutAi != null) ...[
                      const SizedBox(height: 8),
                      TextButton(
                        key: AppKeys.startupContinueWithoutAiButton,
                        onPressed: _retrying
                            ? null
                            : () => _runAction(widget.onContinueWithoutAi!),
                        child: Text(context.l10n.continueWithoutAi),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
