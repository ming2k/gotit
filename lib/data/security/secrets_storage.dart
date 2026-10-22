import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class SecretsStorage {
  static const FlutterSecureStorage _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(resetOnError: true),
    iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock),
  );

  static FlutterSecureStorage? _mockStorage;

  @visibleForTesting
  static void setMockStorage(FlutterSecureStorage mock) {
    _mockStorage = mock;
  }

  static FlutterSecureStorage get _activeStorage => _mockStorage ?? _storage;

  static Future<void> writeSecret(String key, String value) async {
    try {
      await _activeStorage
          .write(key: key, value: value)
          .timeout(const Duration(milliseconds: 500));
    } catch (_) {
      // In environments where native secure storage is unavailable (e.g. headless tests),
      // we fail gracefully or let fallback handle it.
    }
  }

  static Future<String?> readSecret(String key) async {
    try {
      return await _activeStorage
          .read(key: key)
          .timeout(const Duration(milliseconds: 500));
    } catch (_) {
      return null;
    }
  }

  static Future<void> deleteSecret(String key) async {
    try {
      await _activeStorage
          .delete(key: key)
          .timeout(const Duration(milliseconds: 500));
    } catch (_) {}
  }
}
