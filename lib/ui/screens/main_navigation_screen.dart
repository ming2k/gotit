import 'package:flutter/material.dart';
import '../../data/repositories/book_repository.dart';
import '../../data/repositories/collection_repository.dart';
import '../../data/repositories/study_session_repository.dart';
import '../../domain/services/package_service.dart';
import 'collections/collections_screen.dart';
import 'home/home_screen.dart';
import 'records/records_screen.dart';
import 'settings/settings_screen.dart';

class MainNavigationScreen extends StatefulWidget {
  final BookRepository bookRepository;
  final StudySessionRepository sessionRepository;
  final CollectionRepository collectionRepository;
  final PackageService packageService;

  const MainNavigationScreen({
    super.key,
    required this.bookRepository,
    required this.sessionRepository,
    required this.collectionRepository,
    required this.packageService,
  });

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen> {
  int _currentIndex = 0;

  @override
  Widget build(BuildContext context) {
    final List<Widget> pages = [
      HomeScreen(
        bookRepository: widget.bookRepository,
        sessionRepository: widget.sessionRepository,
        packageService: widget.packageService,
      ),
      RecordsScreen(
        sessionRepository: widget.sessionRepository,
        bookRepository: widget.bookRepository,
      ),
      CollectionsScreen(
        collectionRepository: widget.collectionRepository,
      ),
      SettingsScreen(
        packageService: widget.packageService,
      ),
    ];

    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: pages,
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: (index) {
          setState(() => _currentIndex = index);
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.menu_book_outlined),
            selectedIcon: Icon(Icons.menu_book_rounded),
            label: 'Library',
          ),
          NavigationDestination(
            icon: Icon(Icons.history_outlined),
            selectedIcon: Icon(Icons.history_rounded),
            label: 'Records',
          ),
          NavigationDestination(
            icon: Icon(Icons.bookmark_border_rounded),
            selectedIcon: Icon(Icons.bookmark_rounded),
            label: 'Collections',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings_rounded),
            label: 'Settings',
          ),
        ],
      ),
    );
  }
}
