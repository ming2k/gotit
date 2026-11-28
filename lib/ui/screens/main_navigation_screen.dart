import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config/app_environment.dart';
import '../../core/constants/app_keys.dart';
import '../../data/repositories/book_repository.dart';
import '../../data/repositories/collection_repository.dart';
import '../../data/repositories/study_session_repository.dart';
import '../../domain/services/package_service.dart';
import '../../l10n/l10n.dart';
import 'collections/collections_screen.dart';
import 'home/home_screen.dart';
import 'records/records_screen.dart';
import 'settings/settings_screen.dart';

/// Top-level shell with tab-scoped nested navigation.
///
/// Implements the native iOS HIG & Android M3 multiple back stack paradigm:
/// - The compact 56 dp bottom bar stays anchored while users drill down into
///   secondary pages within any tab (Settings sub-pages, Book details, etc.).
/// - Re-tapping the active tab destination pops that tab back to its root.
/// - Back navigation pops within the current tab first, then switches to the
///   initial tab (Library), and finally minimizes/exits the application.
/// - Full-screen immersive flows (practice quiz, test exam) push on the root
///   navigator to conceal the bottom bar during sessions.
class MainNavigationScreen extends StatefulWidget {
  final BookRepository bookRepository;
  final StudySessionRepository sessionRepository;
  final CollectionRepository collectionRepository;
  final PackageService packageService;
  final AppEnvironment environment;
  final DemoSeedPort? demoSeeder;

  const MainNavigationScreen({
    super.key,
    required this.bookRepository,
    required this.sessionRepository,
    required this.collectionRepository,
    required this.packageService,
    this.environment = const AppEnvironment.prod(),
    this.demoSeeder,
  });

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen> {
  int _currentIndex = 0;
  final ValueNotifier<int> _settingsRefresh = ValueNotifier<int>(0);

  final List<GlobalKey<NavigatorState>> _navigatorKeys = [
    GlobalKey<NavigatorState>(debugLabel: 'Tab_Library'),
    GlobalKey<NavigatorState>(debugLabel: 'Tab_Records'),
    GlobalKey<NavigatorState>(debugLabel: 'Tab_Collections'),
    GlobalKey<NavigatorState>(debugLabel: 'Tab_Settings'),
  ];

  Widget _buildTabNavigator({required int index, required Widget rootPage}) {
    return Navigator(
      key: _navigatorKeys[index],
      onGenerateRoute: (routeSettings) {
        return MaterialPageRoute<void>(
          settings: routeSettings,
          builder: (_) => rootPage,
        );
      },
    );
  }

  @override
  void dispose() {
    _settingsRefresh.dispose();
    super.dispose();
  }

  void _onDestinationSelected(int index) {
    if (index == 3) _settingsRefresh.value++;
    if (_currentIndex == index) {
      // Native behavior: tapping the active tab pops back to its root.
      _navigatorKeys[index].currentState?.popUntil((route) => route.isFirst);
    } else {
      setState(() => _currentIndex = index);
    }
  }

  void _handleBackNavigation(bool didPop) {
    if (didPop) return;
    final currentNav = _navigatorKeys[_currentIndex].currentState;
    if (currentNav != null && currentNav.canPop()) {
      currentNav.pop();
      return;
    }
    if (_currentIndex != 0) {
      setState(() => _currentIndex = 0);
      return;
    }
    SystemNavigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) => _handleBackNavigation(didPop),
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        body: IndexedStack(
          index: _currentIndex,
          children: [
            _buildTabNavigator(
              index: 0,
              rootPage: HomeScreen(
                bookRepository: widget.bookRepository,
                sessionRepository: widget.sessionRepository,
                packageService: widget.packageService,
                demoSeeder: widget.demoSeeder,
              ),
            ),
            _buildTabNavigator(
              index: 1,
              rootPage: RecordsScreen(
                sessionRepository: widget.sessionRepository,
                bookRepository: widget.bookRepository,
              ),
            ),
            _buildTabNavigator(
              index: 2,
              rootPage: CollectionsScreen(
                collectionRepository: widget.collectionRepository,
              ),
            ),
            _buildTabNavigator(
              index: 3,
              rootPage: SettingsScreen(
                packageService: widget.packageService,
                refreshSignal: _settingsRefresh,
                environment: widget.environment,
              ),
            ),
          ],
        ),
        bottomNavigationBar: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(
              top: BorderSide(
                color: Theme.of(context).colorScheme.outlineVariant
                    .withValues(alpha: 0.6),
                width: 0.8,
              ),
            ),
          ),
          child: NavigationBar(
            key: AppKeys.mainNavigationBar,
            height: 50,
            indicatorColor: Colors.transparent,
            overlayColor: const WidgetStatePropertyAll<Color>(
              Colors.transparent,
            ),
            selectedIndex: _currentIndex,
            onDestinationSelected: _onDestinationSelected,
            destinations: [
              NavigationDestination(
                key: AppKeys.navLibrary,
                icon: Padding(
                  padding: EdgeInsets.only(top: 2),
                  child: Icon(Icons.book_rounded),
                ),
                selectedIcon: Padding(
                  padding: EdgeInsets.only(top: 2),
                  child: Icon(Icons.book_rounded),
                ),
                label: context.l10n.navLibrary,
              ),
              NavigationDestination(
                key: AppKeys.navRecords,
                icon: Padding(
                  padding: EdgeInsets.only(top: 2),
                  child: Icon(Icons.history_rounded),
                ),
                selectedIcon: Padding(
                  padding: EdgeInsets.only(top: 2),
                  child: Icon(Icons.history_rounded),
                ),
                label: context.l10n.navRecords,
              ),
              NavigationDestination(
                key: AppKeys.navCollections,
                icon: Padding(
                  padding: EdgeInsets.only(top: 2),
                  child: Icon(Icons.bookmark_border_rounded),
                ),
                selectedIcon: Padding(
                  padding: EdgeInsets.only(top: 2),
                  child: Icon(Icons.bookmark_rounded),
                ),
                label: context.l10n.navCollections,
              ),
              NavigationDestination(
                key: AppKeys.navSettings,
                icon: Padding(
                  padding: EdgeInsets.only(top: 2),
                  child: Icon(Icons.settings_rounded),
                ),
                selectedIcon: Padding(
                  padding: EdgeInsets.only(top: 2),
                  child: Icon(Icons.settings_rounded),
                ),
                label: context.l10n.navSettings,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
