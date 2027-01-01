import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_keys.dart';
import '../../../core/errors/crash_reporter.dart';
import '../../../domain/services/ai_provider_catalog.dart';
import '../../../l10n/l10n.dart';
import 'components/settings_page_scaffold.dart';
import 'components/settings_widgets.dart';

class PrivacySettingsScreen extends StatelessWidget {
  final AiProviderDef provider;

  const PrivacySettingsScreen({super.key, required this.provider});

  @override
  Widget build(BuildContext context) {
    final strings = context.l10n;
    // Use the sinks installed at startup, which may have fallen back to local
    // logging even when the build was configured for remote reporting.
    final reporter = context.watch<CrashReporter?>();
    final remote =
        reporter is SentryCrashReporter ||
        reporter is CompositeCrashReporter &&
            reporter.reporters.any((sink) => sink is SentryCrashReporter);
    final style = Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.5);

    Widget section(Key key, String title, String body, [String? note]) =>
        SettingsSection(
          key: key,
          title: title,
          child: SettingsCard(
            padding: const EdgeInsets.all(16),
            child: SizedBox(
              width: double.infinity,
              child: Text(note == null ? body : '$body\n\n$note', style: style),
            ),
          ),
        );

    return SettingsPageScaffold(
      key: AppKeys.privacyScreen,
      title: strings.privacyTitle,
      children: [
        section(
          AppKeys.privacyDevice,
          strings.privacyDeviceTitle,
          strings.privacyDeviceBody,
        ),
        section(
          AppKeys.privacyBackup,
          strings.privacyBackupTitle,
          strings.privacyBackupBody,
        ),
        section(
          AppKeys.privacyAi,
          strings.privacyAiTitle,
          strings.privacyAiProvider(provider.name),
          strings.privacyAiBody,
        ),
        section(
          AppKeys.privacyKeys,
          strings.privacyKeysTitle,
          strings.privacyKeysBody,
        ),
        section(
          AppKeys.privacyDiagnostics,
          strings.privacyDiagnosticsTitle,
          strings.privacyDiagnosticsBody,
          remote
              ? strings.privacyDiagnosticsRemote
              : strings.privacyDiagnosticsLocal,
        ),
        section(
          AppKeys.privacyDeletion,
          strings.privacyDeletionTitle,
          strings.privacyDeletionBody,
          strings.privacyDeletionLimits,
        ),
      ],
    );
  }

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties.add(StringProperty('providerId', provider.id));
  }
}
