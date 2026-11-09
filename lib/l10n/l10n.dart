import 'package:flutter/widgets.dart';

import 'app_localizations.dart';

export 'app_localizations.dart';

extension L10nContext on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this);

  String sessionModeLabel(String mode) {
    switch (mode.toLowerCase()) {
      case 'practice':
        return l10n.modePractice;
      case 'test':
        return l10n.modeTest;
      case 'preview':
        return l10n.modePreview;
      default:
        return mode;
    }
  }
}
