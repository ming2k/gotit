import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/domain/services/ai_provider_catalog.dart';
import 'package:gotit/ui/screens/settings/components/provider_logo.dart';
import 'package:gotit/ui/screens/settings/components/settings_widgets.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _pump(WidgetTester tester, String providerId) {
  return tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: ProviderLogo(providerId: providerId)),
    ),
  );
}

void main() {
  testWidgets('first-party providers render their brand mark', (tester) async {
    for (final id in ['estuary', 'deepseek', 'google-ai-studio', 'openai']) {
      await _pump(tester, id);
      expect(find.byType(Image), findsOneWidget, reason: id);
      expect(find.byType(SettingsIconBadge), findsNothing, reason: id);
    }
  });

  testWidgets('relays and custom gateways fall back to the hub badge', (
    tester,
  ) async {
    for (final id in ['opencode-go', 'custom']) {
      await _pump(tester, id);
      expect(find.byType(Image), findsNothing, reason: id);
      expect(find.byType(SettingsIconBadge), findsOneWidget, reason: id);
    }
  });

  test('every catalog logo id refers to a real provider', () {
    final ids = AiProviderCatalog.providers.map((p) => p.id).toSet();
    for (final id in ['estuary', 'deepseek', 'google-ai-studio', 'openai']) {
      expect(ids, contains(id));
      expect(ProviderLogo.hasLogo(id), isTrue);
    }
  });
}
