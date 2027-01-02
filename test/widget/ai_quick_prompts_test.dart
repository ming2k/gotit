import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/core/constants/app_keys.dart';
import 'package:gotit/data/repositories/settings_repository.dart';
import 'package:gotit/data/security/secret_store.dart';
import 'package:gotit/l10n/l10n.dart';
import 'package:gotit/ui/screens/settings/ai_tutor_settings_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/test_app.dart';

void main() {
  late SettingsRepository settings;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    settings = SettingsRepository(
      await SharedPreferences.getInstance(),
      InMemorySecretStore(),
    );
    addTearDown(settings.dispose);
  });

  Future<void> tap(WidgetTester tester, Key key) async {
    final target = find.byKey(key);
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Future<void> open(WidgetTester tester, {Locale? compactLocale}) async {
    tester.view
      ..physicalSize = compactLocale == null
          ? const Size(400, 1000)
          : compactPhoneSize
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: settings,
        child: localizedApp(
          const AiTutorSettingsScreen(),
          locale: compactLocale ?? const Locale('en'),
          textScale: compactLocale == null ? 1 : maxSupportedTextScale,
        ),
      ),
    );
    await tester.scrollUntilVisible(
      find.byKey(AppKeys.aiQuickPromptsTile),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tap(tester, AppKeys.aiQuickPromptsTile);
  }

  testWidgets('customize, hide, reorder and restore quick prompts', (
    tester,
  ) async {
    await open(tester);
    final explain = AppKeys.aiQuickPromptItem('explain');
    final hint = AppKeys.aiQuickPromptItem('hint');
    await tap(tester, explain);
    expect(find.text('Explain this question'), findsOneWidget);
    expect(find.byKey(AppKeys.aiQuickPromptDelete), findsNothing);
    await tester.enterText(
      find.byKey(AppKeys.aiQuickPromptLabel),
      ' Teach me ',
    );
    await tap(tester, AppKeys.aiQuickPromptSave);
    expect(find.text('Teach me'), findsOneWidget);
    expect(settings.aiQuickPrompts.first.prompt, isNull);
    await tap(tester, AppKeys.aiQuickPromptToggle('explain'));
    expect(settings.aiQuickPrompts.first.enabled, isFalse);

    final drag = find.byKey(AppKeys.aiQuickPromptDrag('hint'));
    final gesture = await tester.startGesture(tester.getCenter(drag));
    await gesture.moveTo(tester.getCenter(find.byKey(explain)));
    await tester.pumpAndSettle();
    await gesture.up();
    await tester.pumpAndSettle();
    expect(settings.aiQuickPrompts.first.id, 'hint');
    expect(
      tester.getTopLeft(find.byKey(hint)).dy,
      lessThan(tester.getTopLeft(find.byKey(explain)).dy),
    );

    await tap(tester, AppKeys.aiQuickPromptReset);
    await tap(tester, AppKeys.dialogCancelButton);
    expect(settings.aiQuickPrompts.first.id, 'hint');
    await tap(tester, AppKeys.aiQuickPromptReset);
    await tap(tester, AppKeys.dialogConfirmButton);
    expect(settings.aiQuickPrompts.first.id, 'explain');
    expect(settings.aiQuickPrompts.first.enabled, isTrue);
    expect(find.text('Explain it'), findsOneWidget);
  });

  testWidgets(
    'reject empty input, save a custom prompt, cancel edits and confirm deletion',
    (tester) async {
      await open(tester);
      await tap(tester, AppKeys.aiQuickPromptAdd);
      await tester.enterText(find.byKey(AppKeys.aiQuickPromptLabel), 'Compare');
      await tester.enterText(find.byKey(AppKeys.aiQuickPromptMessage), '  ');
      await tester.pump();
      expect(
        tester
            .widget<TextButton>(find.byKey(AppKeys.aiQuickPromptSave))
            .onPressed,
        isNull,
      );
      await tester.enterText(
        find.byKey(AppKeys.aiQuickPromptMessage),
        'Compare both methods.',
      );
      await tap(tester, AppKeys.aiQuickPromptSave);
      final saved = settings.aiQuickPrompts.last;
      expect(saved.prompt, 'Compare both methods.');
      expect(saved.isCustom, isTrue);

      await tap(tester, AppKeys.aiQuickPromptItem(saved.id));
      await tester.enterText(find.byKey(AppKeys.aiQuickPromptLabel), 'Discard');
      await tap(tester, AppKeys.aiQuickPromptCancel);
      expect(find.text('Compare'), findsOneWidget);
      await tap(tester, AppKeys.aiQuickPromptItem(saved.id));
      await tap(tester, AppKeys.aiQuickPromptDelete);
      await tap(tester, AppKeys.dialogConfirmButton);
      expect(settings.aiQuickPrompts.any((p) => p.id == saved.id), isFalse);
    },
  );

  for (final locale in AppLocalizations.supportedLocales) {
    testWidgets('compact prompt list and editor at 2x ($locale)', (
      tester,
    ) async {
      await open(tester, compactLocale: locale);
      final item = AppKeys.aiQuickPromptItem('explain');
      await tester.scrollUntilVisible(find.byKey(item), 160);
      for (final key in [
        item,
        AppKeys.aiQuickPromptDrag('explain'),
        AppKeys.aiQuickPromptToggle('explain'),
        AppKeys.aiQuickPromptAdd,
      ]) {
        expect(
          tester.getSize(find.byKey(key)).shortestSide,
          greaterThanOrEqualTo(48),
        );
      }
      await tester.scrollUntilVisible(
        find.byKey(AppKeys.aiQuickPromptItem('mistake')),
        150,
      );
      await tap(tester, AppKeys.aiQuickPromptItem('mistake'));
      expect(find.textContaining('{response}'), findsWidgets);
      await tester.enterText(
        find.byKey(AppKeys.aiQuickPromptMessage),
        'Review {response}',
      );
      await tap(tester, AppKeys.aiQuickPromptSave);
      expect(
        settings.aiQuickPrompts.singleWhere((p) => p.id == 'mistake').prompt,
        'Review {response}',
      );
    });
  }
}
