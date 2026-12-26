import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_icons.dart';
import '../../l10n/l10n.dart';

class AppErrorWidget extends StatelessWidget {
  final String? debugMessage;

  const AppErrorWidget({super.key, this.debugMessage});

  @override
  Widget build(BuildContext context) {
    final localizations = Localizations.of<AppLocalizations>(
      context,
      AppLocalizations,
    );
    final message =
        localizations?.sectionDisplayError ??
        'This section could not be displayed.';
    return Material(
      color: Theme.of(context).colorScheme.surface,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                AppIcons.error,
                color: Theme.of(context).colorScheme.error,
                size: AppIconSize.emptyState,
              ),
              const SizedBox(height: 12),
              Text(
                message,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              if (debugMessage != null) ...[
                const SizedBox(height: 8),
                Text(
                  debugMessage!,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties.add(
      StringProperty('debugMessage', debugMessage, defaultValue: null),
    );
  }
}
