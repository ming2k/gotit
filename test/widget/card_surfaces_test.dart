import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/ui/common/metric_card.dart';
import 'package:gotit/ui/common/app_card.dart';
import 'package:gotit/ui/screens/settings/components/settings_widgets.dart';
import 'package:material_ui/material_ui.dart';

import '../support/test_app.dart';

void main() {
  ShapeDecoration decorationOf(WidgetTester tester, Type type) {
    final container = tester.widget<Container>(
      find.descendant(of: find.byType(type), matching: find.byType(Container)),
    );
    return container.decoration! as ShapeDecoration;
  }

  for (final brightness in Brightness.values) {
    testWidgets('cards use a distinct fill without an outline in $brightness', (
      tester,
    ) async {
      await pumpLocalized(
        tester,
        const Scaffold(
          body: Column(
            children: [
              AppCard(child: Text('Library')),
              SettingsCard(child: Text('Settings')),
              MetricCard(label: 'Answered', value: '3/28'),
            ],
          ),
        ),
        dark: brightness == Brightness.dark,
      );

      final theme = Theme.of(tester.element(find.byType(Scaffold)));
      final surface = theme.colorScheme.surface;
      expect(surface, isNot(theme.scaffoldBackgroundColor));
      final card = tester.widget<Material>(
        find.descendant(
          of: find.byType(AppCard),
          matching: find.byType(Material),
        ),
      );
      expect(card.color, surface);
      expect((card.shape! as RoundedRectangleBorder).side, BorderSide.none);

      for (final type in [SettingsCard, MetricCard]) {
        final decoration = decorationOf(tester, type);
        expect(decoration.color, surface);
        expect(decoration.shape, card.shape);
      }
    });
  }

  testWidgets('a settings warning can still request an explicit outline', (
    tester,
  ) async {
    const warning = BorderSide(color: Colors.red);
    await pumpLocalized(
      tester,
      const Scaffold(
        body: SettingsCard(borderSide: warning, child: Text('Reset')),
      ),
    );
    final decoration = decorationOf(tester, SettingsCard);
    expect((decoration.shape as RoundedRectangleBorder).side, warning);
  });
}
