import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../data/models/question.dart';
import '../../../common/markdown_view.dart';

class QuestionStem extends StatelessWidget {
  const QuestionStem({super.key, required this.question, this.imageBasePath});

  final Question question;
  final String? imageBasePath;

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties
      ..add(IntProperty('questionId', question.id))
      ..add(
        FlagProperty(
          'hasPassage',
          value: question.parentContent?.isNotEmpty ?? false,
          ifTrue: 'passage',
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (question.displayPassage case final passage?
            when passage.isNotEmpty) ...[
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
            ),
            child: MarkdownView(
              data: passage,
              imageBasePath: imageBasePath,
              style: theme.textTheme.bodyLarge?.copyWith(height: 1.5),
            ),
          ),
          const SizedBox(height: 16),
        ],
        MarkdownView(
          data: question.displayStem,
          imageBasePath: imageBasePath,
          style: theme.textTheme.titleLarge?.copyWith(
            fontSize: 19,
            fontWeight: FontWeight.w600,
            height: 1.5,
          ),
        ),
      ],
    );
  }
}
