import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:path/path.dart' as p;

class MarkdownView extends StatelessWidget {
  final String data;
  final String? imageBasePath;
  final TextStyle? style;
  final Color? color;

  const MarkdownView({
    super.key,
    required this.data,
    this.imageBasePath,
    this.style,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final baseStyle = style ?? theme.textTheme.bodyLarge ?? const TextStyle();
    final textColor = color ?? baseStyle.color ?? theme.colorScheme.onSurface;

    return MarkdownBody(
      data: data,
      selectable: true,
      imageBuilder: (uri, title, alt) {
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
      },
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
}
