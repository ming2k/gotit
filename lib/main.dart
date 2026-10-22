import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'core/theme/app_theme.dart';
import 'data/repositories/book_repository.dart';
import 'data/repositories/collection_repository.dart';
import 'data/repositories/settings_repository.dart';
import 'data/repositories/study_session_repository.dart';
import 'domain/services/package_service.dart';
import 'ui/screens/main_navigation_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  final settingsRepository = await SettingsRepository.create();

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: settingsRepository),
      ],
      child: const GotItApp(),
    ),
  );
}

class GotItApp extends StatelessWidget {
  const GotItApp({super.key});

  ThemeMode _resolveThemeMode(String mode) {
    switch (mode.toLowerCase()) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      default:
        return ThemeMode.system;
    }
  }

  Locale? _resolveLocale(String mode) {
    switch (mode.toLowerCase()) {
      case 'zh':
      case 'zh_cn':
      case 'chinese':
        return const Locale('zh', 'CN');
      case 'en':
      case 'english':
        return const Locale('en', 'US');
      default:
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsRepository>();
    final bookRepo = BookRepository();
    final sessionRepo = StudySessionRepository();
    final collectionRepo = CollectionRepository();
    final packageService = PackageService();

    return MaterialApp(
      title: 'GotIt',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: _resolveThemeMode(settings.themeMode),
      locale: _resolveLocale(settings.locale),
      home: MainNavigationScreen(
        bookRepository: bookRepo,
        sessionRepository: sessionRepo,
        collectionRepository: collectionRepo,
        packageService: packageService,
      ),
    );
  }
}
