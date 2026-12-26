import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/core/theme/app_icons.dart';
import 'package:gotit/ui/screens/settings/components/provider_logo.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final brightness in Brightness.values) {
    testWidgets('provider badges load distinct marks in $brightness', (
      tester,
    ) async {
      final theme = ThemeData(brightness: brightness);
      final marks = {
        'deepseek': 'deepseek',
        'opencode-go': 'opencode-${brightness.name}',
        'google-ai-studio': 'aistudio',
        'openai': 'openai',
      };
      for (final entry in marks.entries) {
        expect(ProviderLogo.hasLogo(entry.key), isTrue);
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Scaffold(body: ProviderLogo(providerId: entry.key, size: 28)),
          ),
        );
        final svg = tester.widget<SvgPicture>(find.byType(SvgPicture));
        final loader = svg.bytesLoader as SvgAssetLoader;
        expect(loader.assetName, 'assets/provider_logos/${entry.value}.svg');
        expect(
          tester.getSize(find.byType(ProviderLogo)),
          const Size.square(28),
        );
        final monochrome =
            entry.key == 'google-ai-studio' || entry.key == 'openai';
        expect(
          svg.colorFilter,
          monochrome
              ? ColorFilter.mode(theme.colorScheme.onSurface, BlendMode.srcIn)
              : null,
        );
        await tester.runAsync(() async {
          final picture = await vg.loadPicture(loader, null);
          expect(picture.size.isEmpty, isFalse);
          picture.picture.dispose();
        });
      }
    });
  }

  testWidgets('custom gateway has a network badge', (tester) async {
    expect(ProviderLogo.hasLogo('custom'), isFalse);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: ProviderLogo(providerId: 'custom')),
      ),
    );
    expect(find.byIcon(AppIcons.provider), findsOneWidget);
    expect(find.byType(SvgPicture), findsNothing);
  });
}
