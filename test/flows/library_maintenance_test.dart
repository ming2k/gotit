import 'dart:async';
import 'dart:io';

import 'package:ezp/ezp.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/core/constants/app_keys.dart';
import 'package:gotit/core/state/library_state.dart';
import 'package:gotit/data/database/app_database.dart';
import 'package:gotit/data/models/book.dart';
import 'package:gotit/data/security/secret_store.dart';
import 'package:gotit/domain/services/package_service.dart';
import 'package:gotit/l10n/l10n.dart';
import 'package:gotit/platform/app_capabilities.dart';
import 'package:gotit/platform/app_paths.dart';
import 'package:gotit/platform/app_services.dart';
import 'package:gotit/platform/file_dialog.dart';
import 'package:gotit/ui/common/backup_actions.dart';
import 'package:gotit/ui/common/library_task.dart';
import 'package:gotit/ui/screens/home/import_feedback.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../support/sqlite.dart';
import '../support/test_app.dart';

class _Files extends PlatformFileDialog {
  final File file;
  const _Files(this.file) : super(useNativeDialogs: false);

  @override
  Future<File?> pickFile({
    required List<String> extensions,
    String? title,
  }) async => file;

  @override
  Future<File?> saveFile({
    required String suggestedName,
    required List<String> extensions,
    String? title,
  }) async => file;
}

void main() {
  setUpAll(useWidgetSqlite);
  late LibraryState library;
  late AppServices services;
  late File file;
  late ShareResultStatus shareStatus;

  setUp(() async {
    library = LibraryState();
    addTearDown(library.dispose);
    final root = await Directory.systemTemp.createTemp('library-flow-');
    addTearDown(() => root.delete(recursive: true));
    file = File('${root.path}/test.gotitbackup');
    final paths = DirectoryAppPaths(root);
    final database = AppDatabase(
      factory: databaseFactory,
      path: await paths.databaseFile(),
    );
    addTearDown(database.close);
    final db = await database.database;
    await db.insert('books', {
      'contentHash': 'book1',
      'sourceName': 'book.ezp',
      'totalQuestions': 1,
      'createdAt': 1,
      'updatedAt': 1,
    });
    await db.insert('questions', {
      'bookId': 1,
      'content': 'Q',
      'questionType': 'fill_blank',
    });
    shareStatus = ShareResultStatus.success;
    services = AppServices(
      paths: paths,
      capabilities: AppCapabilities.mobile,
      databaseFactory: databaseFactory,
      secretStore: InMemorySecretStore(),
      database: database,
      fileDialog: _Files(file),
      platformName: 'test',
      share: (params) async {
        expect(params.files!.single.path, file.path);
        expect(params.sharePositionOrigin!.isEmpty, isFalse);
        return ShareResult('test', shareStatus);
      },
    );
  });

  Future<BuildContext> pump(
    WidgetTester tester,
    Locale locale, {
    bool dark = false,
  }) async {
    await pumpLocalized(
      tester,
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: library),
          Provider.value(value: services),
        ],
        child: const Scaffold(body: SizedBox.shrink()),
      ),
      locale: locale,
      dark: dark,
      surface: compactPhoneSize,
      textScale: maxSupportedTextScale,
    );
    return tester.element(find.byType(Scaffold));
  }

  for (final locale in AppLocalizations.supportedLocales) {
    testWidgets('progress excludes a second operation and back ($locale)', (
      tester,
    ) async {
      final context = await pump(tester, locale);
      final wait = Completer<void>();
      final running = runLibraryTask(context, context.l10n.validatingBackup, (
        progress,
      ) async {
        await wait.future;
        return progress.cancelled;
      }, canCancel: true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byKey(AppKeys.libraryProgress), findsOneWidget);
      expect(await library.run(() async => fail('concurrent write')), isNull);
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(find.byKey(AppKeys.libraryProgress), findsOneWidget);
      await tester.tap(find.byKey(AppKeys.libraryCancel));
      await tester.pump();
      wait.complete();
      expect(await running, isTrue);
      await tester.pumpAndSettle();
      expect(find.byKey(AppKeys.libraryProgress), findsNothing);
      expect(await library.run(() async => 1), 1);
    });
    testWidgets('localize the validator path without raw errors ($locale)', (
      tester,
    ) async {
      final context = await pump(tester, locale);
      const path = 'nodes[0].questions[2].answer';
      final feedback = importFeedback(
        context.l10n,
        ImportResult.failure(
          failure: ImportFailure.archive,
          issues: const [ImportIssue(path, 'raw learner content')],
        ),
      );
      expect(feedback, contains(context.l10n.packageAnswerError(path)));
      expect(feedback, isNot(contains('raw learner content')));
    });
  }

  for (final status in ShareResultStatus.values) {
    testWidgets('share sheet outcome $status', (tester) async {
      final context = await pump(
        tester,
        const Locale('en'),
        dark: status == ShareResultStatus.dismissed,
      );
      shareStatus = status;
      await tester.runAsync(() => exportLibrary(context));
      await tester.pumpAndSettle();
      final strings = context.l10n;
      expect(
        find.text(switch (status) {
          ShareResultStatus.success => strings.backupShared,
          ShareResultStatus.dismissed => strings.backupDismissed,
          ShareResultStatus.unavailable => strings.backupUnconfirmed,
        }),
        findsOneWidget,
      );
      expect(
        find.text(strings.retry),
        status == ShareResultStatus.success ? findsNothing : findsOneWidget,
      );
      if (status != ShareResultStatus.success) {
        expect(find.byKey(AppKeys.backupRetry), findsOneWidget);
        await expectLater(tester, meetsGuideline(textContrastGuideline));
      }
      expect(file.existsSync(), isTrue);
      expect(library.revision, 0);
    });
  }

  // The archive is validated before deciding which confirmation is safe.
  Future<void> beginRestore(WidgetTester tester, BuildContext context) async {
    await tester.runAsync(() async {
      unawaited(restoreLibrary(context));
      final timer = Stopwatch()..start();
      while (find.byKey(AppKeys.confirmationDialog).evaluate().isEmpty) {
        if (timer.elapsed.inSeconds > 5) fail('Backup was not validated');
        await Future<void>.delayed(const Duration(milliseconds: 10));
        await tester.pump();
      }
    });
    await tester.pumpAndSettle();
  }

  for (final locale in AppLocalizations.supportedLocales) {
    testWidgets('Bank export and scoped confirmation at 2x ($locale)', (
      tester,
    ) async {
      final context = await pump(tester, locale);
      final strings = context.l10n;
      const bank = Book(
        id: 1,
        contentHash: 'book1',
        sourceName: 'book.ezp',
        createdAt: 1,
        updatedAt: 1,
      );
      await tester.runAsync(() async {
        unawaited(exportQuestionBank(context, bank));
        await Future<void>.delayed(Duration.zero);
      });
      await tester.pumpAndSettle();
      expect(find.text(strings.exportBankMessage('book.ezp')), findsOneWidget);
      final confirm = find.byKey(AppKeys.dialogConfirmButton);
      expect(confirm.hitTestable(), findsOneWidget);
      await tester.runAsync(() async {
        await tester.tap(confirm);
        final timer = Stopwatch()..start();
        while (!file.existsSync() ||
            find.byKey(AppKeys.libraryProgress).evaluate().isNotEmpty) {
          if (timer.elapsed.inSeconds > 5) fail('Bank export did not complete');
          await Future<void>.delayed(const Duration(milliseconds: 10));
          await tester.pump();
        }
      });
      await tester.pumpAndSettle();
      expect(find.text(strings.backupShared), findsOneWidget);
      await beginRestore(tester, context);
      expect(find.text(strings.replaceBankMessage('book.ezp')), findsOneWidget);
      expect(find.text(strings.restoreMessage), findsNothing);
      expect(confirm.hitTestable(), findsOneWidget);
      await tester.runAsync(() async {
        await tester.tap(find.byKey(AppKeys.dialogCancelButton));
        await Future<void>.delayed(const Duration(milliseconds: 150));
      });
      await tester.pumpAndSettle();
      expect(library.revision, 0);
      expect(find.byKey(AppKeys.libraryProgress), findsNothing);
    });
  }

  testWidgets('restore confirms before replacing and invalidates cached tabs', (
    tester,
  ) async {
    final context = await pump(tester, const Locale('zh'));
    await tester.runAsync(() async {
      await exportLibrary(context);
      await services.database.clearAll();
    });
    await tester.pumpAndSettle();
    await beginRestore(tester, context);
    expect(find.text(context.l10n.restoreMessage), findsOneWidget);
    expect(library.revision, 0);
    await tester.runAsync(() async {
      await tester.tap(find.byKey(AppKeys.dialogConfirmButton));
      final timer = Stopwatch()..start();
      while (find.byKey(AppKeys.libraryResultClose).evaluate().isEmpty) {
        if (timer.elapsed.inSeconds > 5) fail('Restore did not complete');
        await Future<void>.delayed(const Duration(milliseconds: 10));
        await tester.pump();
      }
    });
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.byKey(AppKeys.libraryResultClose));
      await Future<void>.delayed(Duration.zero);
    });
    await tester.pumpAndSettle();
    expect(library.revision, 1);
    final rows = await tester.runAsync(
      () async => (await services.database.database).query('books'),
    );
    expect(rows!.single['sourceName'], 'book.ezp');
  });
}
