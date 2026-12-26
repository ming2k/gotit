import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/data/repositories/settings_repository.dart';
import 'package:gotit/data/security/secret_store.dart';
import 'package:gotit/domain/services/ai_provider_catalog.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Retired provider cleanup', () {
    const oldKey = 'ai.api_key.estuary';

    test('the implicit old default cannot supply a key or endpoint', () async {
      SharedPreferences.setMockInitialValues({
        'ai_model': 'old-model',
        'ai_protocol': 'gemini',
        'ai_base_url': 'https://old.example.test',
        'ai_reasoning': 'high',
        'ai_connection_profiles_v2':
            '{"estuary":{"selectedModel":"old-model"}}',
      });
      final store = InMemorySecretStore(initial: {oldKey: 'retired-key'});
      final settings = await SettingsRepository.create(secretStore: store);

      expect(settings.aiProvider, 'deepseek');
      expect(settings.aiModel, 'deepseek-flash');
      expect(settings.aiProtocol, AiProtocol.responses);
      expect(settings.aiBaseUrl, 'https://api.deepseek.com');
      expect(settings.aiReasoning, AiReasoning.auto);
      expect(settings.aiApiKey, isEmpty);
      expect(settings.aiConnectionProfiles, isEmpty);
      expect(await store.read(oldKey), isNull);

      await settings.setAiApiKey('new-key');
      final reopened = await SettingsRepository.create(secretStore: store);
      expect(reopened.aiApiKey, 'new-key');
      expect(reopened.aiConnectionProfiles.keys, ['deepseek']);
    });

    test('explicit selection restores the saved DeepSeek profile', () async {
      SharedPreferences.setMockInitialValues({
        'ai_provider': 'estuary',
        'ai_base_url': 'https://old.example.test',
        'ai_connection_profiles_v2': '''
          {"estuary": {}, "deepseek": {"selectedModel":"deepseek-v4-pro"}}
        ''',
      });
      final store = InMemorySecretStore(
        initial: {oldKey: 'retired-key', 'ai.api_key.deepseek': 'saved-key'},
      );
      final settings = await SettingsRepository.create(secretStore: store);

      expect(settings.aiProvider, 'deepseek');
      expect(settings.aiModel, 'deepseek-v4-pro');
      expect(settings.aiBaseUrl, 'https://api.deepseek.com');
      expect(settings.aiApiKey, 'saved-key');
      expect(settings.aiConnectionProfiles.keys, ['deepseek']);
      expect(await store.read(oldKey), isNull);
    });

    test(
      'keeps an active gateway and retries cleanup after degraded startup',
      () async {
        SharedPreferences.setMockInitialValues({
          'ai_provider': 'custom',
          'ai_base_url': 'https://gateway.example.test',
          'ai_connection_profiles_v2': '{"estuary":{},"custom":{}}',
        });
        final store = InMemorySecretStore(
          initial: {oldKey: 'retired-key', 'ai.api_key.custom': 'gateway-key'},
        );
        final offline = await SettingsRepository.create(
          secretStore: const UnavailableSecretStore(),
        );
        expect(offline.aiConnectionProfiles.keys, ['custom']);
        expect(offline.aiApiKey, isEmpty);

        final settings = await SettingsRepository.create(secretStore: store);
        expect(settings.aiProvider, 'custom');
        expect(settings.aiBaseUrl, 'https://gateway.example.test');
        expect(settings.aiApiKey, 'gateway-key');
        expect(await store.read(oldKey), isNull);
      },
    );
  });

  test(
    'startup purges legacy plaintext keys and never copies them back',
    () async {
      SharedPreferences.setMockInitialValues({
        'ai_api_key': 'legacy-plaintext-key',
        'ai_connection_profiles':
            '{"deepseek":{"apiKey":"legacy-profile-key"}}',
      });
      final prefs = await SharedPreferences.getInstance();
      final store = InMemorySecretStore();

      final settings = await SettingsRepository.create(secretStore: store);

      expect(settings.aiApiKey, '');
      expect(prefs.containsKey('ai_api_key'), isFalse);
      expect(prefs.containsKey('ai_connection_profiles'), isFalse);
      expect(
        store.read(SettingsRepository.secretKeyFor('deepseek')),
        completion(isNull),
      );
    },
  );

  test(
    'writes credentials only to the secret store and never preferences',
    () async {
      final prefs = await SharedPreferences.getInstance();
      final store = InMemorySecretStore();
      final settings = SettingsRepository(prefs, store);

      await settings.setAiApiKey('sk-production-secret');

      expect(await store.read('ai.api_key.deepseek'), 'sk-production-secret');
      expect(settings.aiApiKey, 'sk-production-secret');
      for (final key in prefs.getKeys()) {
        final value = prefs.get(key);
        expect(
          value.toString().contains('sk-production-secret'),
          isFalse,
          reason: 'preference $key must not contain the credential',
        );
      }
    },
  );

  test('profile JSON is secret-free', () async {
    final prefs = await SharedPreferences.getInstance();
    final settings = SettingsRepository(prefs, InMemorySecretStore());

    await settings.setAiApiKey('sk-one');
    await settings.setAiBaseUrl('https://example.test');
    await settings.switchProvider('openai');
    await settings.setAiApiKey('sk-two');

    final profiles = prefs.getString(
      SettingsRepository.keyAiConnectionProfiles,
    );
    expect(profiles, isNotNull);
    expect(profiles, isNot(contains('sk-one')));
    expect(profiles, isNot(contains('sk-two')));
    expect(profiles, isNot(contains('apiKey')));
  });

  test(
    'switching providers restores each provider key from secure storage',
    () async {
      final prefs = await SharedPreferences.getInstance();
      final store = InMemorySecretStore();
      final settings = SettingsRepository(prefs, store);

      await settings.setAiApiKey('deepseek-key');
      await settings.switchProvider('openai');
      expect(settings.aiApiKey, '');
      await settings.setAiApiKey('openai-key');

      await settings.switchProvider('deepseek');
      expect(settings.aiApiKey, 'deepseek-key');

      await settings.switchProvider('openai');
      expect(settings.aiApiKey, 'openai-key');
    },
  );

  test('secure storage write failure leaves the previous key intact', () async {
    final store = InMemorySecretStore(
      initial: {'ai.api_key.deepseek': 'old-key'},
      failWrites: true,
    );
    final settings = await SettingsRepository.create(secretStore: store);
    expect(settings.aiApiKey, 'old-key');

    await expectLater(
      settings.setAiApiKey('new-key'),
      throwsA(isA<SecretStoreException>()),
    );
    expect(settings.aiApiKey, 'old-key');
    expect(await store.read('ai.api_key.deepseek'), 'old-key');
  });

  test(
    'degraded store starts without AI but refuses to fake a saved key',
    () async {
      final settings = await SettingsRepository.create(
        secretStore: const UnavailableSecretStore(),
      );
      expect(settings.aiApiKey, '');
      await expectLater(
        settings.setAiApiKey('sk-should-not-save'),
        throwsA(isA<SecretStoreException>()),
      );
      expect(settings.aiApiKey, '');
    },
  );

  test('startup fails closed when secure storage cannot be read', () async {
    final store = InMemorySecretStore(failReads: true);
    await expectLater(
      SettingsRepository.create(secretStore: store),
      throwsA(isA<SecretStoreException>()),
    );
  });
}
