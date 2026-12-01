import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;

import '../data/models/practice_scope.dart';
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

  String reviewSetLabel(ReviewSet set) => switch (set) {
    ReviewSet.mistakes => l10n.reviewMistakes,
    ReviewSet.starred => l10n.reviewStarred,
  };

  /// Coarse, localized "how long ago" for [timestampMs] (epoch milliseconds).
  String relativeTime(int timestampMs, {DateTime? now}) {
    final then = DateTime.fromMillisecondsSinceEpoch(timestampMs);
    final diff = (now ?? DateTime.now()).difference(then);
    if (diff.inMinutes < 1) return l10n.relativeJustNow;
    if (diff.inHours < 1) return l10n.relativeMinutes(diff.inMinutes);
    if (diff.inDays < 1) return l10n.relativeHours(diff.inHours);
    if (diff.inDays < 7) return l10n.relativeDays(diff.inDays);
    return DateFormat.MMMd(l10n.localeName).format(then);
  }

  /// Localized date and time, e.g. "Dec 1, 2026 14:05".
  String dateTime(int timestampMs) =>
      DateFormat.yMMMd(l10n.localeName)
          .add_Hm()
          .format(DateTime.fromMillisecondsSinceEpoch(timestampMs));
}
