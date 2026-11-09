import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/l10n/l10n.dart';

void main() {
  testWidgets('resolves English and Simplified Chinese resources', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Builder(builder: (context) => Text(context.l10n.navLibrary)),
      ),
    );
    expect(find.text('Library'), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('zh'),
        home: Builder(builder: (context) => Text(context.l10n.navLibrary)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('题库'), findsOneWidget);
  });
}
