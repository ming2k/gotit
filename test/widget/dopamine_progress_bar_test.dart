import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/ui/common/dopamine_progress_bar.dart';
import 'package:material_ui/material_ui.dart';

import '../support/test_app.dart';

void main() {
  final bar = find.byType(DopamineProgressBar);
  final colors = find.descendant(of: bar, matching: find.byType(ColoredBox));

  for (final dark in [false, true]) {
    testWidgets('Practice progress is thin and readable (dark: $dark)', (
      tester,
    ) async {
      await pumpLocalized(
        tester,
        const Scaffold(body: DopamineProgressBar(progress: 0.25)),
        surface: compactPhoneSize,
        dark: dark,
      );
      expect(tester.getSize(bar), const Size(320, 2));
      expect(tester.getSize(colors.last), const Size(80, 2));
      expect(
        find.descendant(of: bar, matching: find.byType(ExcludeSemantics)),
        findsOneWidget,
      );

      final track = tester.widget<ColoredBox>(colors.first).color;
      final fill = tester.widget<ColoredBox>(colors.last).color;
      expect(HSVColor.fromColor(fill).saturation, lessThan(0.08));
      final l1 = track.computeLuminance() + 0.05;
      final l2 = fill.computeLuminance() + 0.05;
      expect(l1 > l2 ? l1 / l2 : l2 / l1, greaterThanOrEqualTo(3));
    });
  }

  testWidgets('Reduced motion applies clamped progress immediately', (
    tester,
  ) async {
    Future<void> show(double progress) => tester.pumpWidget(
      localizedApp(
        Scaffold(
          body: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: SizedBox(
              width: 200,
              child: DopamineProgressBar(progress: progress, height: 3),
            ),
          ),
        ),
      ),
    );

    await show(-0.1);
    expect(tester.getSize(colors.last), const Size(0, 3));
    await show(1.1);
    expect(tester.getSize(colors.last), const Size(200, 3));
  });
}
