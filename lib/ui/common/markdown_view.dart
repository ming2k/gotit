import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:path/path.dart' as p;

class MarkdownView extends StatelessWidget {
  final String data;
  final String? imageBasePath;
  final TextStyle? style;
  final Color? color;
  final bool selectable;

  const MarkdownView({
    super.key,
    required this.data,
    this.imageBasePath,
    this.style,
    this.color,
    this.selectable = true,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final baseStyle = style ?? theme.textTheme.bodyLarge ?? const TextStyle();
    final textColor = color ?? baseStyle.color ?? theme.colorScheme.onSurface;

    if (!data.contains(r'$')) {
      return MarkdownBody(
        data: data,
        selectable: selectable,
        imageBuilder: _buildImage,
        styleSheet: MarkdownStyleSheet.fromTheme(theme).copyWith(
          p: baseStyle.copyWith(
            color: textColor,
            fontSize: baseStyle.fontSize ?? 16,
            height: 1.5,
          ),
          code: TextStyle(
            fontFamily: 'monospace',
            fontSize: 14,
            backgroundColor: theme.colorScheme.surfaceContainerHighest,
          ),
          codeblockDecoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
            ),
          ),
        ),
      );
    }

    // When text contains LaTeX math notation ($...$ or $$...$$)
    final lines = data.split('\n');
    final List<Widget> widgets = [];

    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) {
        widgets.add(const SizedBox(height: 8));
        continue;
      }

      // Display math $$...$$
      if (trimmed.startsWith(r'$$') &&
          trimmed.endsWith(r'$$') &&
          trimmed.length > 4) {
        final formula = trimmed.substring(2, trimmed.length - 2).trim();
        widgets.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Center(
              child: Math.tex(
                formula,
                mathStyle: MathStyle.display,
                textStyle: baseStyle.copyWith(color: textColor, fontSize: 18),
                onErrorFallback: (err) =>
                    Text(trimmed, style: baseStyle.copyWith(color: textColor)),
              ),
            ),
          ),
        );
        continue;
      }

      // Inline math and mixed text
      if (trimmed.contains(r'$')) {
        final spans = _parseLatexSpans(
          trimmed,
          baseStyle.copyWith(color: textColor),
        );
        widgets.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: selectable
                ? SelectableText.rich(TextSpan(children: spans))
                : Text.rich(TextSpan(children: spans)),
          ),
        );
      } else {
        widgets.add(
          MarkdownBody(
            data: line,
            selectable: selectable,
            imageBuilder: _buildImage,
            styleSheet: MarkdownStyleSheet.fromTheme(theme).copyWith(
              p: baseStyle.copyWith(
                color: textColor,
                fontSize: baseStyle.fontSize ?? 16,
                height: 1.5,
              ),
            ),
          ),
        );
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: widgets,
    );
  }

  List<InlineSpan> _parseLatexSpans(String text, TextStyle baseTextStyle) {
    final List<InlineSpan> spans = [];
    final regex = RegExp(r'(\$\$[\s\S]+?\$\$|\$.+?\$)');
    int lastMatchEnd = 0;

    for (final match in regex.allMatches(text)) {
      if (match.start > lastMatchEnd) {
        spans.add(
          TextSpan(
            text: text.substring(lastMatchEnd, match.start),
            style: baseTextStyle,
          ),
        );
      }

      final matchText = match.group(0)!;
      final bool isBlock =
          matchText.startsWith(r'$$') && matchText.endsWith(r'$$');
      final formula = isBlock
          ? matchText.substring(2, matchText.length - 2).trim()
          : matchText.substring(1, matchText.length - 1).trim();

      spans.add(
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Math.tex(
            formula,
            mathStyle: isBlock ? MathStyle.display : MathStyle.text,
            textStyle: baseTextStyle,
            onErrorFallback: (_) => Text(matchText, style: baseTextStyle),
          ),
        ),
      );
      lastMatchEnd = match.end;
    }

    if (lastMatchEnd < text.length) {
      spans.add(
        TextSpan(text: text.substring(lastMatchEnd), style: baseTextStyle),
      );
    }

    return spans;
  }

  Widget _buildImage(Uri uri, String? title, String? alt) {
    if (uri.scheme == 'http' || uri.scheme == 'https') {
      return Image.network(uri.toString());
    }
    if (imageBasePath != null) {
      final localPath = p.join(imageBasePath!, uri.path);
      final file = File(localPath);
      if (file.existsSync()) {
        return Image.file(file);
      }
    }
    return const SizedBox.shrink();
  }
}
