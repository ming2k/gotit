import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/core/config/app_environment.dart';
import 'package:gotit/core/constants/app_keys.dart';
import 'package:gotit/core/errors/crash_reporter.dart';
import 'package:gotit/core/theme/app_icons.dart';
import 'package:gotit/data/database/app_database.dart';
import 'package:gotit/data/repositories/settings_repository.dart';
import 'package:gotit/domain/services/ai_provider_catalog.dart';
import 'package:gotit/data/security/secret_store.dart';
import 'package:gotit/domain/services/package_service.dart';
import 'package:gotit/l10n/l10n.dart';
import 'package:gotit/platform/app_capabilities.dart';
import 'package:gotit/platform/app_paths.dart';
import 'package:gotit/platform/file_dialog.dart';
import 'package:gotit/ui/screens/settings/components/settings_widgets.dart';
import 'package:gotit/ui/screens/settings/privacy_settings_screen.dart';
import 'package:gotit/ui/screens/settings/settings_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../support/sqlite.dart';
import '../support/test_app.dart';

void main() {
  setUpAll(useFfiSqlite);

  late SettingsRepository settingsRepo;
  late PackageService packageService;
  late Database db;
  late AppDatabase appDb;
  late Directory tmp;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    settingsRepo = SettingsRepository(prefs, InMemorySecretStore());
    tmp = Directory.systemTemp.createTempSync('gotit_settings_test_');
    addTearDown(() {
      if (tmp.existsSync()) tmp.deleteSync(recursive: true);
    });

    db = await databaseFactory.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: AppDatabase.schemaVersion,
        onCreate: (db, version) async {
          await AppDatabase.createSchema(db);
        },
      ),
    );
    appDb = AppDatabase.attach(db);
    packageService = PackageService(
      paths: DirectoryAppPaths(tmp),
      database: appDb,
    );
  });

  tearDown(() async {
    await db.close();
  });

  Widget createSettingsScreen({
    AppEnvironment environment = const AppEnvironment.prod(),
    AppCapabilities capabilities = AppCapabilities.mobile,
    double textScale = 1.0,
    Locale? locale,
  }) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: settingsRepo),
        Provider<AppDatabase>.value(value: appDb),
        Provider<AppPaths>.value(value: DirectoryAppPaths(tmp)),
        Provider<AppCapabilities>.value(value: capabilities),
        Provider<FileDialogPort>.value(
          value: PlatformFileDialog(useNativeDialogs: false),
        ),
      ],
      child: MaterialApp(
        key: ValueKey(environment.flavor),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: locale,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: SettingsScreen(
          packageService: packageService,
          environment: environment,
          demoSeeder: environment.isDev ? _NoopDemoSeeder() : null,
        ),
      ),
    );
  }

  Future<void> pumpSettings(
    WidgetTester tester, {
    Size size = const Size(800, 1600),
    AppEnvironment environment = const AppEnvironment.prod(),
    AppCapabilities capabilities = AppCapabilities.mobile,
    double textScale = 1.0,
    Locale? locale,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.runAsync(() async {
      await tester.pumpWidget(
        createSettingsScreen(
          environment: environment,
          capabilities: capabilities,
          textScale: textScale,
          locale: locale,
        ),
      );
      await Future.delayed(const Duration(milliseconds: 100));
    });
    await tester.pumpAndSettle();
  }

  Future<void> openSettingsPage(WidgetTester tester, String title) async {
    if (title == 'AI Tutor') {
      await tester.tap(find.byKey(AppKeys.settingsTileAiTutor));
    } else {
      await tester.tap(find.text(title).first);
    }
    await tester.pumpAndSettle();
  }

  testWidgets('Settings hub renders second-level entries without a hero', (
    tester,
  ) async {
    await pumpSettings(tester);

    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Preferences & AI'), findsNothing);

    // Hub exposes one entry per second-level page instead of a long scroll.
    expect(find.text('Appearance'), findsOneWidget);
    expect(find.text('Practice & Feedback'), findsOneWidget);
    expect(find.text('AI TUTOR'), findsOneWidget);
    expect(find.text('Data & Storage'), findsOneWidget);
    expect(find.text('Privacy & Data'), findsOneWidget);

    // AI entry names the feature on the left and the active provider on the
    // right; key status lives on the detail page, not in the cramped hub row.
    final aiTile = find.byKey(AppKeys.settingsTileAiTutor);
    expect(
      find.descendant(of: aiTile, matching: find.text('AI Tutor')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: aiTile, matching: find.text('DeepSeek')),
      findsOneWidget,
    );
    expect(find.text('No Key'), findsNothing);

    // All chevrons in the hub rows are consistently pinned to the far-right edge
    final chevrons = find.byIcon(AppIcons.next);
    expect(chevrons, findsNWidgets(5));
    final firstChevronRight = tester.getRect(chevrons.at(0)).right;
    for (int i = 1; i < chevrons.evaluate().length; i++) {
      expect(
        tester.getRect(chevrons.at(i)).right,
        closeTo(firstChevronRight, 0.5),
      );
    }
  });

  testWidgets(
    'privacy explains the configured AI provider and crash reporting',
    (tester) async {
      const context = CrashContext(
        appVersion: 'test',
        buildNumber: '1',
        schemaVersion: AppDatabase.schemaVersion,
        platform: 'test',
      );
      // No SDK initialization or network calls are needed to inspect the sinks.
      final reporter = CompositeCrashReporter([
        LocalCrashReporter(context),
        SentryCrashReporter(dsn: '', context: context),
      ]);
      await pumpLocalized(
        tester,
        Provider<CrashReporter>.value(
          value: reporter,
          child: PrivacySettingsScreen(
            provider: AiProviderCatalog.resolve('opencode-go'),
          ),
        ),
      );
      await tester.scrollUntilVisible(find.byKey(AppKeys.privacyAi), 250);
      expect(find.textContaining('OpenCode Go'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(AppKeys.privacyDiagnostics),
        250,
      );
      expect(find.textContaining('Sentry'), findsOneWidget);
      expect(find.textContaining('unless you share them'), findsNothing);
    },
  );

  testWidgets('Appearance page changes theme mode in repository', (
    tester,
  ) async {
    await pumpSettings(tester);
    await openSettingsPage(tester, 'Appearance');

    expect(find.text('THEME'), findsOneWidget);
    expect(settingsRepo.themeMode, 'system');

    await tester.tap(find.text('Light'));
    await tester.pumpAndSettle();
    expect(settingsRepo.themeMode, 'light');

    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(settingsRepo.themeMode, 'dark');

    await tester.tap(find.text('System').first);
    await tester.pumpAndSettle();
    expect(settingsRepo.themeMode, 'system');

    // Language selection
    expect(settingsRepo.locale, 'system');
    await tester.tap(find.text('中文'));
    await tester.pumpAndSettle();
    expect(settingsRepo.locale, 'zh');

    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    expect(settingsRepo.locale, 'en');
  });

  testWidgets('Practice page focuses on study feedback without exam volume', (
    tester,
  ) async {
    await pumpSettings(tester, size: const Size(800, 2000));
    await openSettingsPage(tester, 'Practice & Feedback');

    expect(find.text('STUDY & QUIZ EXPERIENCE'), findsOneWidget);
    expect(find.text('EXAM & TEST MODE'), findsNothing);
  });

  testWidgets('Practice page switches toggle study settings', (tester) async {
    await pumpSettings(tester, size: const Size(800, 2000));
    await openSettingsPage(tester, 'Practice & Feedback');

    expect(settingsRepo.hapticMode.name, 'standard');
    expect(settingsRepo.autoAdvance, true);
    await tester.tap(find.text('Auto Advance'));
    await tester.pumpAndSettle();
    expect(settingsRepo.autoAdvance, false);

    expect(settingsRepo.confettiEffect, isFalse);
    for (final enabled in [true, false]) {
      await tester.tap(find.byKey(AppKeys.switchConfettiEffect));
      await tester.pumpAndSettle();
      expect(settingsRepo.confettiEffect, enabled);
      final reopened = await SettingsRepository.create(
        secretStore: InMemorySecretStore(),
      );
      expect(reopened.confettiEffect, enabled);
      reopened.dispose();
    }

    expect(settingsRepo.showAnalysis, true);
    await tester.tap(find.text('Show Explanations'));
    await tester.pumpAndSettle();
    expect(settingsRepo.showAnalysis, false);
  });

  testWidgets('desktop capability hides the haptic toggle', (tester) async {
    await pumpSettings(
      tester,
      size: const Size(800, 2000),
      capabilities: AppCapabilities.desktop,
    );
    await openSettingsPage(tester, 'Practice & Feedback');

    expect(find.byKey(AppKeys.hapticModeTile), findsNothing);
    expect(find.byKey(AppKeys.switchSoundEffects), findsOneWidget);
  });

  testWidgets('AI Tutor page renders provider fields and picks reasoning', (
    tester,
  ) async {
    await pumpSettings(tester, size: const Size(800, 3200));
    expect(settingsRepo.aiModel, 'deepseek-flash');

    await openSettingsPage(tester, 'AI Tutor');

    expect(find.text('CONNECTION'), findsOneWidget);
    expect(find.text('MODEL & REASONING'), findsOneWidget);
    expect(find.text('TUTOR PROMPT CONTEXT INCLUSIONS'), findsOneWidget);
    // The provider/model summary card is gone; "thinking mode" is retired.
    expect(find.text('No Key'), findsNothing);
    expect(find.textContaining('Thinking'), findsNothing);

    expect(find.byKey(AppKeys.aiReasoningSelector), findsOneWidget);
    expect(settingsRepo.aiReasoning, AiReasoning.auto);
    for (final label in ['Auto', 'Low', 'Medium', 'High']) {
      expect(
        find.descendant(
          of: find.byKey(AppKeys.aiReasoningSelector),
          matching: find.text(label),
        ),
        findsOneWidget,
      );
    }

    await tester.tap(find.text('High'));
    await tester.pumpAndSettle();
    expect(settingsRepo.aiReasoning, AiReasoning.high);
  });

  testWidgets('Reasoning selector offers only levels the model accepts', (
    tester,
  ) async {
    await pumpSettings(tester, size: const Size(800, 3200));
    await settingsRepo.switchProvider('opencode-go');
    await settingsRepo.setAiModel('deepseek-v4.1-flash');

    await openSettingsPage(tester, 'AI Tutor');

    final selector = find.byKey(AppKeys.aiReasoningSelector);
    expect(
      find.descendant(of: selector, matching: find.text('Medium')),
      findsNothing,
    );
    expect(
      find.descendant(of: selector, matching: find.text('High')),
      findsOneWidget,
    );
  });

  testWidgets('Reasoning selector is hidden for non-reasoning models', (
    tester,
  ) async {
    await pumpSettings(tester, size: const Size(800, 3200));
    await settingsRepo.switchProvider('custom');
    await settingsRepo.setAiModel('gpt-4o');

    await openSettingsPage(tester, 'AI Tutor');

    expect(find.byKey(AppKeys.aiReasoningSelector), findsNothing);
  });

  testWidgets('AI Tutor provider picker switches provider via sheet', (
    tester,
  ) async {
    await pumpSettings(tester, size: const Size(800, 3200));
    await openSettingsPage(tester, 'AI Tutor');

    await tester.tap(find.byKey(AppKeys.aiProviderDropdown));
    await tester.pumpAndSettle();
    for (final provider in AiProviderCatalog.providers) {
      expect(find.byKey(AppKeys.aiPickerOption(provider.id)), findsOneWidget);
    }
    await tester.tap(find.byKey(AppKeys.aiPickerOption('opencode-go')));
    await tester.pumpAndSettle();

    expect(settingsRepo.aiProvider, 'opencode-go');
    expect(
      find.descendant(
        of: find.byKey(AppKeys.aiProviderDropdown),
        matching: find.text('OpenCode Go'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('AI Studio lets an existing user select Helium', (tester) async {
    await pumpSettings(tester, size: const Size(800, 3200));
    await settingsRepo.switchProvider('google-ai-studio');
    await settingsRepo.setAiModel('gemini-4-hydrogen');
    await openSettingsPage(tester, 'AI Tutor');
    expect(find.text('Gemini Hydrogen'), findsOneWidget);
    await tester.tap(find.byKey(AppKeys.aiModelDropdown));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(AppKeys.aiPickerOption('gemini-helium')));
    await tester.pumpAndSettle();
    expect(settingsRepo.aiModel, 'gemini-helium');
    expect(find.text('Gemini Helium'), findsOneWidget);
    expect(find.byKey(AppKeys.aiReasoningSelector), findsOneWidget);
  });

  testWidgets('AI Tutor model picker reveals custom model field', (
    tester,
  ) async {
    await pumpSettings(tester, size: const Size(800, 3200));
    await openSettingsPage(tester, 'AI Tutor');
    expect(find.byKey(AppKeys.aiCustomModelField), findsNothing);

    await tester.tap(find.byKey(AppKeys.aiModelDropdown));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(AppKeys.aiPickerOption('__custom__')));
    await tester.pumpAndSettle();

    expect(find.byKey(AppKeys.aiCustomModelField), findsOneWidget);
  });

  testWidgets('AI Tutor connection test surfaces error when key is empty', (
    tester,
  ) async {
    await pumpSettings(tester, size: const Size(800, 3200));
    await openSettingsPage(tester, 'AI Tutor');

    final testBtn = find.text('Test AI Gateway Connection');
    expect(testBtn, findsOneWidget);

    await tester.tap(testBtn);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.textContaining('API Key is empty'), findsOneWidget);
  });

  testWidgets('AI Tutor page resets the system prompt', (tester) async {
    await settingsRepo.setAiSystemPrompt('Custom user prompt');
    expect(settingsRepo.aiSystemPrompt, 'Custom user prompt');

    await pumpSettings(tester, size: const Size(800, 3200));
    await openSettingsPage(tester, 'AI Tutor');

    final resetButton = find.text('Reset');
    expect(resetButton, findsOneWidget);

    await tester.tap(resetButton);
    await tester.pumpAndSettle();

    expect(settingsRepo.aiSystemPrompt, SettingsRepository.defaultSystemPrompt);
  });

  testWidgets('Data page omits QA seeding in prod and exposes it in dev', (
    tester,
  ) async {
    await pumpSettings(tester, size: const Size(800, 2000));
    await openSettingsPage(tester, 'Data & Storage');

    expect(find.text('SAMPLE DATA & QA'), findsNothing);
    expect(find.text('Import 7 Built-in Demo Banks'), findsNothing);
    expect(find.byKey(AppKeys.dataSeedDemoButton), findsNothing);
    expect(find.text('DATA MANAGEMENT'), findsOneWidget);
    expect(find.text('Reset All Data'), findsOneWidget);
    expect(find.textContaining('Questions'), findsWidgets);
    final cards = tester.renderObjectList<RenderBox>(find.byType(SettingsCard));
    expect(cards.map((card) => card.size.width).toSet(), hasLength(1));

    await pumpSettings(
      tester,
      size: const Size(800, 2000),
      environment: AppEnvironment.dev(
        demoSeederFactory: (_) => _NoopDemoSeeder(),
      ),
    );
    expect(find.textContaining('GotIt Dev · Version'), findsOneWidget);
    await openSettingsPage(tester, 'Data & Storage');

    expect(find.text('SAMPLE DATA & QA'), findsOneWidget);
    expect(find.text('Import 7 Built-in Demo Banks'), findsOneWidget);
    expect(find.byKey(AppKeys.dataSeedDemoButton), findsOneWidget);
  });

  group('settings lay out at large text on a compact phone (ADR-0010)', () {
    for (final locale in const [Locale('en'), Locale('zh')]) {
      final variant = '${locale.languageCode} @ ${maxSupportedTextScale}x';

      testWidgets('hub ($variant)', (tester) async {
        await pumpSettings(
          tester,
          size: compactPhoneSize,
          textScale: maxSupportedTextScale,
          locale: locale,
          environment: AppEnvironment.dev(
            demoSeederFactory: (_) => _NoopDemoSeeder(),
          ),
        );
      });

      for (final key in [
        AppKeys.settingsTileAppearance,
        AppKeys.settingsTilePractice,
        AppKeys.settingsTileAiTutor,
        AppKeys.settingsTileData,
        AppKeys.settingsTilePrivacy,
      ]) {
        testWidgets('${key.toString()} page ($variant)', (tester) async {
          await pumpSettings(
            tester,
            size: compactPhoneSize,
            textScale: maxSupportedTextScale,
            locale: locale,
            environment: AppEnvironment.dev(
              demoSeederFactory: (_) => _NoopDemoSeeder(),
            ),
          );
          await tester.ensureVisible(find.byKey(key));
          await tester.pumpAndSettle();
          if (key == AppKeys.settingsTilePrivacy) {
            expect(
              tester.getSize(find.byKey(key)).height,
              greaterThanOrEqualTo(48),
            );
          }
          await tester.tap(find.byKey(key));
          await tester.pumpAndSettle();

          if (key == AppKeys.settingsTilePrivacy) {
            final page = find.byKey(AppKeys.privacyScreen);
            expect(page, findsOneWidget);
            final strings = tester.element(page).l10n;
            for (final (section, text) in [
              (AppKeys.privacyDevice, strings.privacyDeviceBody),
              (AppKeys.privacyBackup, strings.privacyBackupBody),
              (AppKeys.privacyAi, strings.privacyAiProvider('DeepSeek')),
              (AppKeys.privacyKeys, strings.privacyKeysBody),
              (AppKeys.privacyDiagnostics, strings.privacyDiagnosticsLocal),
              (AppKeys.privacyDeletion, strings.privacyDeletionLimits),
            ]) {
              await tester.scrollUntilVisible(find.byKey(section), 300);
              expect(find.textContaining(text), findsOneWidget);
              expect(tester.takeException(), isNull);
            }
            expect(find.textContaining('Sentry'), findsNothing);
          }

          if (key == AppKeys.settingsTileAiTutor) {
            final picker = find.byKey(AppKeys.aiProviderDropdown);
            await tester.ensureVisible(picker);
            await tester.tap(picker);
            await tester.pumpAndSettle();
            final option = find.byKey(AppKeys.aiPickerOption('opencode-go'));
            expect(tester.getSize(option).height, greaterThanOrEqualTo(48));
          }
        });
      }
    }
  });
}

class _NoopDemoSeeder implements DemoSeedPort {
  @override
  Future<void> seedOnFirstLaunch(CrashReporter reporter) async {}

  @override
  Future<int> seedDemoPackages({DemoSeedProgressCallback? onProgress}) async =>
      0;
}
