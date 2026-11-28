import 'package:cupertino_ui/cupertino_ui.dart' show GlobalCupertinoLocalizations;
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;

import 'app_localizations.dart';

export 'app_localizations.dart';

/// Localization delegates for the application's `MaterialApp`.
///
/// The generated `AppLocalizations.localizationsDelegates` pairs the app
/// strings with the legacy `package:flutter_localizations` Material and
/// Cupertino delegates. The app's `MaterialApp` comes from
/// `package:material_ui`, whose `MaterialLocalizations` and
/// `CupertinoLocalizations` types are distinct from the legacy ones, so those
/// delegates must come from the migrated packages as well. Without this, no
/// `MaterialLocalizations` is found for `zh` and the framework reports the
/// locale as unsupported.
const List<LocalizationsDelegate<dynamic>> appLocalizationsDelegates =
    <LocalizationsDelegate<dynamic>>[
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
    ];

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
