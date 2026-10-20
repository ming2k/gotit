import 'package:flutter/material.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:flutter_test/flutter_test.dart';

List<InlineSpan> parseLatexSpans(String text, TextStyle style) {
  final List<InlineSpan> spans = [];
  final regex = RegExp(r'(\$\$[\s\S]+?\$\$|\$.+?\$)');
  int lastMatchEnd = 0;

  for (final match in regex.allMatches(text)) {
    if (match.start > lastMatchEnd) {
      spans.add(TextSpan(
        text: text.substring(lastMatchEnd, match.start),
        style: style,
      ));
    }

    final matchText = match.group(0)!;
    final bool isBlock = matchText.startsWith(r'$$') && matchText.endsWith(r'$$');
    final formula = isBlock
        ? matchText.substring(2, matchText.length - 2).trim()
        : matchText.substring(1, matchText.length - 1).trim();

    spans.add(
      WidgetSpan(
        alignment: PlaceholderAlignment.middle,
        child: Math.tex(
          formula,
          mathStyle: isBlock ? MathStyle.display : MathStyle.text,
          textStyle: style,
          onErrorFallback: (err) => Text(matchText, style: style),
        ),
      ),
    );
    lastMatchEnd = match.end;
  }

  if (lastMatchEnd < text.length) {
    spans.add(TextSpan(
      text: text.substring(lastMatchEnd),
      style: style,
    ));
  }

  return spans;
}

void main() {
  testWidgets('parseLatexSpans parses inline and block formulas', (tester) async {
    const text = r'Calculate $3^2 + 4^2$ and $$\frac{a}{b}$$ correctly.';
    final spans = parseLatexSpans(text, const TextStyle(fontSize: 16));

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Text.rich(TextSpan(children: spans)),
        ),
      ),
    );

    expect(find.byType(Math), findsNWidgets(2));
  });
}
