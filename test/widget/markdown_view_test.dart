import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/core/constants/app_keys.dart';
import 'package:gotit/ui/common/markdown_view.dart';
import 'package:material_ui/material_ui.dart';

import '../support/test_app.dart';

void main() {
  const demo = 'tool/demo_packages/demo-comprehensive';

  testWidgets('inline code in dark explanations has readable contrast', (
    tester,
  ) async {
    await pumpLocalized(
      tester,
      const Scaffold(body: MarkdownView(data: 'Fill color `#90EE90`')),
      dark: true,
    );
    final body = tester.widget<MarkdownBody>(find.byType(MarkdownBody));
    final code = body.styleSheet!.code!;
    final foreground = code.color!.computeLuminance();
    final background = code.backgroundColor!.computeLuminance();
    expect((foreground + .05) / (background + .05), greaterThanOrEqualTo(4.5));
  });

  testWidgets('the demo SVG renders the light green circle on a small phone', (
    tester,
  ) async {
    const boundary = Key('rendered-markdown');
    await pumpLocalized(
      tester,
      const Scaffold(
        body: RepaintBoundary(
          key: boundary,
          child: MarkdownView(
            data: '![SVG Test Image](images/test_vector.svg)',
            imageBasePath: demo,
          ),
        ),
      ),
      surface: compactPhoneSize,
    );
    await tester.pumpAndSettle();
    final svg = find.byType(SvgPicture);
    expect(tester.widget<SvgPicture>(svg).semanticsLabel, 'SVG Test Image');
    final area = find.byKey(boundary);
    final rect = tester.getRect(svg).shift(-tester.getTopLeft(area));
    expect(rect.width, inInclusiveRange(1, compactPhoneSize.width));
    expect(rect.size.aspectRatio, closeTo(4 / 3, 0.01));

    // Sample (240,120) in the 400 × 300 viewBox, away from the star and text.
    final circle = await tester.runAsync(() async {
      final image = await captureImage(tester.element(area));
      try {
        final rgba = await image.toByteData();
        final x = (rect.left + rect.width * .6).round();
        final y = (rect.top + rect.height * .4).round();
        return rgba!.getUint32(4 * (y * image.width + x));
      } finally {
        image.dispose();
      }
    });
    expect(circle, 0x90ee90ff);
  });

  testWidgets('an unavailable SVG displays its alternative text', (
    tester,
  ) async {
    await pumpLocalized(
      tester,
      const Scaffold(
        body: MarkdownView(
          data: '![Diagram](images/missing.SVG)',
          imageBasePath: demo,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(SvgPicture), findsOneWidget);
    expect(find.text('Diagram'), findsOneWidget);
  });

  testWidgets('local images cannot reference files outside the package', (
    tester,
  ) async {
    await pumpLocalized(
      tester,
      const Scaffold(
        body: MarkdownView(
          data: '![A](../outside.svg)\n\n![B](file:///outside.png)',
          imageBasePath: demo,
        ),
      ),
    );
    expect(find.byType(SvgPicture), findsNothing);
    expect(find.byType(Image), findsNothing);
  });

  testWidgets('renders inline and display math with distinct styles', (
    tester,
  ) async {
    await pumpLocalized(
      tester,
      const Scaffold(
        body: MarkdownView(
          data: r'Calculate $3^2 + 4^2$ and $$\frac{a}{b}$$ correctly.',
        ),
      ),
    );
    expect(
      tester.widgetList<Math>(find.byType(Math)).map((math) => math.mathStyle),
      [MathStyle.text, MathStyle.display],
    );
  });

  testWidgets('renders a standalone display formula on a compact phone', (
    tester,
  ) async {
    await pumpLocalized(
      tester,
      const Scaffold(body: MarkdownView(data: r'$$3^2 + 4^2 = 25$$')),
      surface: compactPhoneSize,
      textScale: maxSupportedTextScale,
    );
    expect(tester.widget<Math>(find.byType(Math)).mathStyle, MathStyle.display);
  });

  testWidgets('renders markdown emphasis alongside inline math in stems', (
    tester,
  ) async {
    await pumpLocalized(
      tester,
      const Scaffold(
        body: MarkdownView(data: r'**Formula**: calculate $F = ma$ now.'),
      ),
    );
    expect(find.byType(MarkdownBody), findsOneWidget);
    expect(find.byType(Math), findsOneWidget);
    expect(find.textContaining('Formula'), findsOneWidget);
    expect(find.textContaining('**Formula**'), findsNothing);
  });

  testWidgets('tapping an image opens a zoomable lightbox and closes cleanly', (
    tester,
  ) async {
    await pumpLocalized(
      tester,
      const Scaffold(
        body: MarkdownView(
          data: '![SVG Test Image](images/test_vector.svg)',
          imageBasePath: demo,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(SvgPicture));
    await tester.pumpAndSettle();

    expect(find.byKey(AppKeys.imageLightbox), findsOneWidget);
    expect(find.byType(InteractiveViewer), findsOneWidget);
    expect(find.text('SVG Test Image'), findsOneWidget);

    await tester.tap(find.byKey(AppKeys.imageLightboxCloseButton));
    await tester.pumpAndSettle();
    expect(find.byKey(AppKeys.imageLightbox), findsNothing);

    await tester.tap(find.byType(SvgPicture));
    await tester.pumpAndSettle();
    expect(find.byKey(AppKeys.imageLightbox), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byKey(AppKeys.imageLightbox), findsNothing);
  });

  testWidgets('zoomImages false disables the image lightbox', (tester) async {
    await pumpLocalized(
      tester,
      const Scaffold(
        body: MarkdownView(
          data: '![SVG Test Image](images/test_vector.svg)',
          imageBasePath: demo,
          zoomImages: false,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(SvgPicture));
    await tester.pumpAndSettle();
    expect(find.byKey(AppKeys.imageLightbox), findsNothing);
  });
}
