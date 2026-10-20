import 'package:flutter/material.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Math.tex renders without crash', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Math.tex(r'3^2 + 4^2 = 25'),
        ),
      ),
    );
    expect(find.byType(Math), findsOneWidget);
  });
}
