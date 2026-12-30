import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:material_ui/material_ui.dart';

/// Keep the prompt, response and explanation in one top-aligned scroll view.
class PracticeQuestionLayout extends StatelessWidget {
  final Widget? reading;
  final Widget questionBody;
  final Widget? explanation;
  final bool hasChoices;
  final VoidCallback? onUserScroll;
  final Key? contentKey;

  const PracticeQuestionLayout({
    super.key,
    required this.reading,
    required this.questionBody,
    this.explanation,
    required this.hasChoices,
    this.onUserScroll,
    this.contentKey,
  });

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties
      ..add(FlagProperty('hasChoices', value: hasChoices, ifTrue: 'choices'))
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
      ..add(
        FlagProperty(
          'hasContentKey',
          value: contentKey != null,
          ifTrue: 'keyed',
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
          // Reserve a little extra room for one-line prompts. Longer prompts
          // consume this allowance without moving the start of the question.
          final promptMinHeight = hasChoices && constraints.hasBoundedHeight
              ? (constraints.maxHeight * .12).clamp(0.0, 72.0)
              : 0.0;
          return SingleChildScrollView(
            primary: false,
            padding: EdgeInsets.fromLTRB(16, hasChoices ? 20 : 12, 16, 12),
            child: Column(
              key: contentKey,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (reading != null)
                  ConstrainedBox(
                    constraints: BoxConstraints(minHeight: promptMinHeight),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        reading!,
                        SizedBox(height: hasChoices ? 24 : 20),
                      ],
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
