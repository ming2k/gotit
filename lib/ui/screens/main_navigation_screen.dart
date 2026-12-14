import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config/app_environment.dart';
import '../../core/constants/app_keys.dart';
import '../../data/repositories/book_repository.dart';
import '../../data/repositories/review_repository.dart';
import '../../data/repositories/study_session_repository.dart';
import '../../domain/services/package_service.dart';
import '../../l10n/l10n.dart';
import 'home/home_screen.dart';
import 'review/review_screen.dart';
import 'settings/settings_screen.dart';
import 'test/test_hub_screen.dart';

/// Top-level shell with tab-scoped nested navigation: Library, Review, Test,
/// and Settings (ADR-0018).
///
/// Implements the native iOS HIG & Android M3 multiple back stack paradigm:
/// - The compact bottom bar stays anchored while users drill down into
///   secondary pages within any tab (Settings sub-pages, Book details, etc.).
/// - Re-tapping the active tab destination pops that tab back to its root.
/// - Back navigation pops within the current tab first, then switches to the
///   initial tab (Library), and finally minimizes/exits the application.
/// - Full-screen immersive flows (practice quiz, test exam) push on the root
///   navigator to conceal the bottom bar during sessions.
class MainNavigationScreen extends StatefulWidget {
  final BookRepository bookRepository;
  final StudySessionRepository sessionRepository;
  final ReviewRepository reviewRepository;
  final PackageService packageService;
  final AppEnvironment environment;
  final DemoSeedPort? demoSeeder;
  final ValueListenable<int>? homeRefreshSignal;

  const MainNavigationScreen({
    super.key,
    required this.bookRepository,
    required this.sessionRepository,
    required this.reviewRepository,
    required this.packageService,
    this.environment = const AppEnvironment.prod(),
    this.demoSeeder,
    this.homeRefreshSignal,
  });

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties
      ..add(EnumProperty<AppFlavor>('flavor', environment.flavor))
      ..add(
        FlagProperty(
          'demoSeeding',
          value: demoSeeder != null,
          ifTrue: 'demo seeding',
        ),
      );
  }
}

class _MainNavigationScreenState extends State<MainNavigationScreen> {
  static const int _libraryTab = 0;
  static const int _reviewTab = 1;
  static const int _testTab = 2;
  static const int _settingsTab = 3;

  int _currentIndex = _libraryTab;
  final List<bool> _activatedTabs = [true, false, false, false];
  final ValueNotifier<int> _libraryRefresh = ValueNotifier<int>(0);
  final ValueNotifier<int> _reviewRefresh = ValueNotifier<int>(0);
  final ValueNotifier<int> _testRefresh = ValueNotifier<int>(0);
  late final Listenable _librarySignal = Listenable.merge([
    _libraryRefresh,
    widget.homeRefreshSignal,
  ]);
  final ValueNotifier<int> _settingsRefresh = ValueNotifier<int>(0);

  final List<GlobalKey<NavigatorState>> _navigatorKeys = [
    GlobalKey<NavigatorState>(debugLabel: 'Tab_Library'),
    GlobalKey<NavigatorState>(debugLabel: 'Tab_Review'),
    GlobalKey<NavigatorState>(debugLabel: 'Tab_Test'),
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
    _libraryRefresh.dispose();
    _reviewRefresh.dispose();
    _testRefresh.dispose();
    _settingsRefresh.dispose();
    super.dispose();
  }

  void _onDestinationSelected(int index) {
    // Kept-alive tabs refresh on reveal; actions elsewhere change them.
    if (_activatedTabs[index]) {
      if (index == _libraryTab) _libraryRefresh.value++;
      if (index == _reviewTab) _reviewRefresh.value++;
      if (index == _testTab) _testRefresh.value++;
      if (index == _settingsTab) _settingsRefresh.value++;
    }
    if (_currentIndex == index) {
      // Native behavior: tapping the active tab pops back to its root.
      _navigatorKeys[index].currentState?.popUntil((route) => route.isFirst);
    } else {
      setState(() {
        _activatedTabs[index] = true;
        _currentIndex = index;
      });
    }
  }

  void _handleBackNavigation(bool didPop) {
    if (didPop) return;
    final currentNav = _navigatorKeys[_currentIndex].currentState;
    if (currentNav != null && currentNav.canPop()) {
      currentNav.pop();
      return;
    }
    if (_currentIndex != _libraryTab) {
      setState(() => _currentIndex = _libraryTab);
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
              index: _libraryTab,
              rootPage: HomeScreen(
                bookRepository: widget.bookRepository,
                sessionRepository: widget.sessionRepository,
                packageService: widget.packageService,
                demoSeeder: widget.demoSeeder,
                refreshSignal: _librarySignal,
              ),
            ),
            _activatedTabs[_reviewTab]
                ? _buildTabNavigator(
                    index: _reviewTab,
                    rootPage: ReviewScreen(
                      bookRepository: widget.bookRepository,
                      reviewRepository: widget.reviewRepository,
                      refreshSignal: _reviewRefresh,
                    ),
                  )
                : const SizedBox.shrink(),
            _activatedTabs[_testTab]
                ? _buildTabNavigator(
                    index: _testTab,
                    rootPage: TestHubScreen(
                      bookRepository: widget.bookRepository,
                      sessionRepository: widget.sessionRepository,
                      refreshSignal: _testRefresh,
                    ),
                  )
                : const SizedBox.shrink(),
            _activatedTabs[_settingsTab]
                ? _buildTabNavigator(
                    index: _settingsTab,
                    rootPage: SettingsScreen(
                      packageService: widget.packageService,
                      refreshSignal: _settingsRefresh,
                      environment: widget.environment,
                      demoSeeder: widget.demoSeeder,
                    ),
                  )
                : const SizedBox.shrink(),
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
                icon: const Padding(
                  padding: EdgeInsets.only(top: 2),
                  child: Icon(Icons.book_rounded),
                ),
                selectedIcon: const Padding(
                  padding: EdgeInsets.only(top: 2),
                  child: Icon(Icons.book_rounded),
                ),
                label: context.l10n.navLibrary,
              ),
              NavigationDestination(
                key: AppKeys.navReview,
                icon: const Padding(
                  padding: EdgeInsets.only(top: 2),
                  child: Icon(Icons.bookmark_outline_rounded),
                ),
                selectedIcon: const Padding(
                  padding: EdgeInsets.only(top: 2),
                  child: Icon(Icons.bookmark_rounded),
                ),
                label: context.l10n.navReview,
              ),
              NavigationDestination(
                key: AppKeys.navTest,
                icon: const Padding(
                  padding: EdgeInsets.only(top: 2),
                  child: Icon(Icons.timer_outlined),
                ),
                selectedIcon: const Padding(
                  padding: EdgeInsets.only(top: 2),
                  child: Icon(Icons.timer_rounded),
                ),
                label: context.l10n.navTest,
              ),
              NavigationDestination(
                key: AppKeys.navSettings,
                icon: const Padding(
                  padding: EdgeInsets.only(top: 2),
                  child: Icon(Icons.settings_rounded),
                ),
                selectedIcon: const Padding(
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
