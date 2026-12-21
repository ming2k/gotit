import 'package:flutter_math_fork/flutter_math.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/ui/common/markdown_view.dart';
import 'package:material_ui/material_ui.dart';

import '../support/test_app.dart';

void main() {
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
}
