import 'dart:async';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class SecretStoreException implements Exception {
  final String message;

  const SecretStoreException(this.message);

  @override
  String toString() => message;

  factory SecretStoreException.fromPlatform(String operation) =>
      SecretStoreException('Secure storage $operation failed.');
}

/// Port for credential persistence.
///
/// Implementations must fail closed: a read or write failure is surfaced to the
/// caller and never falls back to plaintext preferences.
abstract class SecretStore {
  Future<String?> read(String key);

  Future<void> write(String key, String value);

  Future<void> delete(String key);

  /// Verifies that the backend can round-trip a value.
  ///
  /// Mobile keystores are assumed available; desktop keyrings are not (missing
  /// Secret Service, locked collection, Flatpak sandbox). Failing here gives the
  /// user an actionable startup error instead of a silent failure the first
  /// time they try to save an AI key.
  Future<void> verify() async {}
}

/// Hardware-backed production adapter.
///
/// Android uses the platform Keystore through `flutter_secure_storage`; iOS uses
/// the Keychain with `first_unlock_this_device` so credentials do not migrate to
/// another device through iCloud Keychain.
class FlutterSecureSecretStore implements SecretStore {
  final FlutterSecureStorage _storage;

  const FlutterSecureSecretStore([FlutterSecureStorage? storage])
    : _storage =
          storage ??
          const FlutterSecureStorage(
            aOptions: AndroidOptions(resetOnError: false),
            iOptions: IOSOptions(
              accessibility: KeychainAccessibility.first_unlock_this_device,
              synchronizable: false,
            ),
          );

  static const Duration _timeout = Duration(seconds: 10);
  static const String probeKey = '__gotit_secret_probe__';

  @override
  Future<void> verify() async {
    final token = DateTime.now().microsecondsSinceEpoch.toString();
    try {
      await write(probeKey, token);
      final roundTrip = await read(probeKey);
      if (roundTrip != token) {
        throw const SecretStoreException(
          'Secure storage is available but did not return the written value.',
        );
      }
      await delete(probeKey);
    } on SecretStoreException {
      rethrow;
    } catch (_) {
      throw SecretStoreException.fromPlatform('probe');
    }
  }

  @override
  Future<String?> read(String key) async {
    try {
      return await _storage.read(key: key).timeout(_timeout);
    } on SecretStoreException {
      rethrow;
    } catch (_) {
      throw SecretStoreException.fromPlatform('read');
    }
  }

  @override
  Future<void> write(String key, String value) async {
    try {
      await _storage.write(key: key, value: value).timeout(_timeout);
    } on SecretStoreException {
      rethrow;
    } catch (_) {
      throw SecretStoreException.fromPlatform('write');
    }
  }

  @override
  Future<void> delete(String key) async {
    try {
      await _storage.delete(key: key).timeout(_timeout);
    } on SecretStoreException {
      rethrow;
    } catch (_) {
      throw SecretStoreException.fromPlatform('delete');
    }
  }
}

/// Degraded adapter used only when the user explicitly chooses to continue
/// without AI after secure storage failed. Reads return no credential; writes
/// fail loudly so the app never pretends a key was saved.
class UnavailableSecretStore implements SecretStore {
  const UnavailableSecretStore();

  @override
  Future<void> verify() async {
    throw const SecretStoreException(
      'Secure storage is unavailable on this device.',
    );
  }

  @override
  Future<String?> read(String key) async => null;

  @override
  Future<void> write(String key, String value) async {
    throw const SecretStoreException(
      'Secure storage is unavailable on this device.',
    );
  }

  @override
  Future<void> delete(String key) async {
    throw const SecretStoreException(
      'Secure storage is unavailable on this device.',
    );
  }
}

/// Deterministic in-memory adapter for tests and development tooling.
class InMemorySecretStore implements SecretStore {
  final Map<String, String> _values;
  final bool failReads;
  final bool failWrites;

  InMemorySecretStore({
    Map<String, String> initial = const {},
    this.failReads = false,
    this.failWrites = false,
  }) : _values = Map.of(initial);

  @override
  Future<void> verify() async {}

  @override
  Future<String?> read(String key) async {
    if (failReads) throw SecretStoreException.fromPlatform('read');
    return _values[key];
  }

  @override
  Future<void> write(String key, String value) async {
    if (failWrites) throw SecretStoreException.fromPlatform('write');
    if (value.isEmpty) {
      _values.remove(key);
    } else {
      _values[key] = value;
    }
  }

  @override
  Future<void> delete(String key) async {
    if (failWrites) throw SecretStoreException.fromPlatform('delete');
    _values.remove(key);
  }
}
