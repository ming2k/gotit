import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/core/theme/app_theme.dart';
import 'package:gotit/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';

/// Smallest phone layout the app supports (iPhone SE 1st gen, logical px).
const Size compactPhoneSize = Size(320, 568);

/// Largest text scale the app commits to laying out without overflow
/// (ADR-0010 accessibility target).
const double maxSupportedTextScale = 2.0;

/// Wraps [home] in a localized app with the production theme.
Widget localizedApp(
  Widget home, {
  Locale locale = const Locale('en'),
  bool dark = false,
  double textScale = 1.0,
}) {
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.lightTheme,
    darkTheme: AppTheme.darkTheme,
    themeMode: dark ? ThemeMode.dark : ThemeMode.light,
    locale: locale,
    localizationsDelegates: appLocalizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(textScale)),
      child: child!,
    ),
    home: home,
  );
}

/// Pumps [home] inside [localizedApp] on a [surface]-sized logical screen and
/// restores the test view afterwards.
Future<void> pumpLocalized(
  WidgetTester tester,
  Widget home, {
  Size surface = const Size(400, 800),
  Locale locale = const Locale('en'),
  bool dark = false,
  double textScale = 1.0,
}) async {
  tester.view
    ..physicalSize = surface
    ..devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    localizedApp(home, locale: locale, dark: dark, textScale: textScale),
  );
  await tester.pump();
}
