import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:material_ui/material_ui.dart';

import 'choice_question_view.dart';

/// Short questions share the same prompt and first-choice positions. A long
/// prompt can grow past its reserved space, scrolling with the answers.
class PracticeQuestionLayout extends StatelessWidget {
  final Widget? reading;
  final Widget questionBody;
  final Widget? explanation;
  final bool lowerChoices;
  final VoidCallback? onUserScroll;

  const PracticeQuestionLayout({
    super.key,
    required this.reading,
    required this.questionBody,
    this.explanation,
    required this.lowerChoices,
    this.onUserScroll,
  });

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties
      ..add(
        FlagProperty('lowerChoices', value: lowerChoices, ifTrue: 'lowered'),
      )
      ..add(
        FlagProperty('hasReading', value: reading != null, ifTrue: 'reading'),
      )
      ..add(
        FlagProperty(
          'hasExplanation',
          value: explanation != null,
          ifTrue: 'explanation',
        ),
      )
      ..add(ObjectFlagProperty<VoidCallback>.has('onUserScroll', onUserScroll));
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<UserScrollNotification>(
      onNotification: (event) {
        if (event.depth == 0 && event.direction != ScrollDirection.idle) {
          onUserScroll?.call();
        }
        return false;
      },
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Leave room for four options on small phones. For short prompts,
          // start the answers near mid-screen, even if there is room below.
          const padding = EdgeInsets.fromLTRB(16, 12, 16, 12);
          final height = constraints.maxHeight;
          final readingHeight = lowerChoices && constraints.hasBoundedHeight
              ? (height -
                        padding.vertical -
                        ChoiceQuestionView.fourRowHeight(context))
                    .clamp(0.0, math.min<double>(height * .45, 360.0))
                    .toDouble()
              : 0.0;
          return SingleChildScrollView(
            padding: padding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (reading != null)
                  ConstrainedBox(
                    constraints: BoxConstraints(minHeight: readingHeight),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [reading!, const SizedBox(height: 20)],
                    ),
                  ),
                questionBody,
                ?explanation,
              ],
            ),
          );
        },
      ),
    );
  }
}
