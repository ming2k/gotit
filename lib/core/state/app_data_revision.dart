import 'package:flutter/foundation.dart';

/// Notifies the navigation shell that the local database and asset directories
/// were replaced (for example by a backup restore) and every screen must reload.
class AppDataRevision extends ChangeNotifier {
  int _revision = 0;

  int get revision => _revision;

  void markDataReplaced() {
    _revision++;
    notifyListeners();
  }
}
