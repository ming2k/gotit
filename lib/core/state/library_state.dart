import 'package:flutter/foundation.dart';

/// Owned by the app, above every route and tab. Reject overlapping work
/// instead of queuing a destructive action against a different library.
class LibraryState extends ChangeNotifier {
  int _revision = 0;
  int get revision => _revision;
  bool _busy = false;
  Object? _recoveryError;
  Object? get recoveryError => _recoveryError;

  void requireRecovery(Object error) {
    _recoveryError = error;
    notifyListeners();
  }

  Future<T?> run<T>(Future<T> Function() action) async {
    if (_busy || _recoveryError != null) return null;
    _busy = true;
    try {
      return await action();
    } finally {
      _busy = false;
    }
  }

  /// Rebuild every tab, including offstage routes with cached entity IDs.
  void markDataReplaced() {
    _revision++;
    notifyListeners();
  }
}
