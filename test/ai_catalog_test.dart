import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/domain/services/ai_provider_catalog.dart';

void main() {
  group('AiProviderCatalog Tests', () {
    test('Default scheme and model', () {
      expect(AiProviderCatalog.defaultProviderId, 'estuary');
      expect(AiProviderCatalog.defaultModelId, 'gemini-3.8-flash-tiered');
    });

    test('Resolves schemes and protocol types', () {
      final estuary = AiProviderCatalog.resolve('estuary');
      expect(estuary.protocol, AiProtocol.gemini);
      expect(estuary.usesCustomHost, true);

      final openAi = AiProviderCatalog.resolve('openai-completion');
      expect(openAi.protocol, AiProtocol.openai);
      expect(openAi.usesCustomHost, false);

      final custom = AiProviderCatalog.resolve('custom-completion');
      expect(custom.protocol, AiProtocol.openai);
      expect(custom.usesCustomHost, true);
    });

    test('Backward compatibility aliases resolve correctly', () {
      expect(AiProviderCatalog.resolve('openai').id, 'openai-completion');
      expect(AiProviderCatalog.resolve('custom-openai').id, 'custom-completion');
      expect(AiProviderCatalog.resolve('non_existent').id, 'estuary');
    });
  });
}
