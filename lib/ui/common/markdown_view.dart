import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../core/theme/app_icons.dart';
import '../../l10n/app_localizations.dart';
import 'image_lightbox.dart';

/// Mirrors `MarkdownStyleSheet.fromTheme` for a [material_ui] [ThemeData].
///
/// `flutter_markdown_plus` still takes the legacy `package:flutter/material.dart`
/// `ThemeData`, which is a *separate* implementation from `material_ui` and is
/// therefore not assignment-compatible. Rebuilding the style sheet from the
/// primitive (widgets-layer) styles keeps this file on a single Material
/// implementation instead of mixing both across the widget tree.
MarkdownStyleSheet _styleSheetFromTheme(ThemeData theme) {
  final bodyMedium = theme.textTheme.bodyMedium;
  return MarkdownStyleSheet(
    a: const TextStyle(color: Colors.blue),
    p: bodyMedium,
    pPadding: EdgeInsets.zero,
    code: bodyMedium!.copyWith(
      color: theme.colorScheme.onSurface,
      backgroundColor: theme.colorScheme.surfaceContainerHighest,
      fontFamily: 'monospace',
      fontSize: bodyMedium.fontSize! * 0.85,
    ),
    h1: theme.textTheme.headlineSmall,
    h1Padding: EdgeInsets.zero,
    h2: theme.textTheme.titleLarge,
    h2Padding: EdgeInsets.zero,
    h3: theme.textTheme.titleMedium,
    h3Padding: EdgeInsets.zero,
    h4: theme.textTheme.bodyLarge,
    h4Padding: EdgeInsets.zero,
    h5: theme.textTheme.bodyLarge,
    h5Padding: EdgeInsets.zero,
    h6: theme.textTheme.bodyLarge,
    h6Padding: EdgeInsets.zero,
    em: const TextStyle(fontStyle: FontStyle.italic),
    strong: const TextStyle(fontWeight: FontWeight.bold),
    del: const TextStyle(decoration: TextDecoration.lineThrough),
    blockquote: bodyMedium,
    img: bodyMedium,
    checkbox: bodyMedium.copyWith(color: theme.primaryColor),
    blockSpacing: 8.0,
    listIndent: 24.0,
    listBullet: bodyMedium,
    listBulletPadding: const EdgeInsets.only(right: 4),
    tableHead: const TextStyle(fontWeight: FontWeight.w600),
    tableBody: bodyMedium,
    tableHeadAlign: TextAlign.center,
    tablePadding: const EdgeInsets.only(bottom: 4.0),
    tableBorder: TableBorder.all(color: theme.dividerColor),
    tableColumnWidth: const FlexColumnWidth(),
    tableCellsPadding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
    tableCellsDecoration: const BoxDecoration(),
    blockquotePadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
    blockquoteDecoration: BoxDecoration(
      color: theme.colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(3),
      border: Border(
        left: BorderSide(color: theme.colorScheme.primary, width: 3),
      ),
    ),
    codeblockPadding: const EdgeInsets.all(8.0),
    codeblockDecoration: BoxDecoration(
      color: theme.cardTheme.color ?? theme.cardColor,
      borderRadius: BorderRadius.circular(2.0),
    ),
    horizontalRuleDecoration: BoxDecoration(
      border: Border(top: BorderSide(width: 5.0, color: theme.dividerColor)),
    ),
  );
}

class MarkdownView extends StatelessWidget {
  final String data;
  final String? imageBasePath;
  final TextStyle? style;
  final Color? color;
  final bool selectable;

  /// Conversational layout with tighter block spacing and
  /// headings scaled down to sit inside a chat bubble.
  final bool dense;

  /// When true, tapping a rendered image opens a full-screen zoomable view.
  final bool zoomImages;

  const MarkdownView({
    super.key,
    required this.data,
    this.imageBasePath,
    this.style,
    this.color,
    this.selectable = true,
    this.dense = false,
    this.zoomImages = true,
  });

  double get _lineHeight => dense ? (style?.height ?? 1.5) : 1.5;

  MarkdownStyleSheet _denseOverrides(
    MarkdownStyleSheet sheet,
    TextStyle base,
    Color textColor,
  ) {
    if (!dense) return sheet;
    final size = base.fontSize ?? 15;
    TextStyle heading(double scale) => base.copyWith(
      color: textColor,
      fontSize: size * scale,
      fontWeight: FontWeight.w600,
      height: 1.3,
    );
    return sheet.copyWith(
      h1: heading(1.2),
      h2: heading(1.12),
      h3: heading(1.05),
      h4: heading(1),
      h5: heading(1),
      h6: heading(1),
      listBullet: base.copyWith(color: textColor, height: _lineHeight),
      blockSpacing: 6,
      listIndent: 20,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final baseStyle = style ?? theme.textTheme.bodyLarge ?? const TextStyle();
    final textColor = color ?? baseStyle.color ?? theme.colorScheme.onSurface;

    return MarkdownBody(
      data: data,
      softLineBreak: dense,
      inlineSyntaxes: [_ChineseStrongSyntax(), _MathSyntax()],
      builders: {'math': _MathBuilder()},
      selectable: selectable,
      imageBuilder: (uri, title, alt) => _buildImage(context, uri, title, alt),
      styleSheet: _denseOverrides(
        _styleSheetFromTheme(theme).copyWith(
          p: baseStyle.copyWith(
            color: textColor,
            fontSize: baseStyle.fontSize ?? 16,
            height: _lineHeight,
          ),
          code: TextStyle(
            color: theme.colorScheme.onSurface,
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
        baseStyle,
        textColor,
      ),
    );
  }

  Widget _buildImage(
    BuildContext context,
    Uri uri,
    String? title,
    String? alt,
  ) {
    final label = alt?.trim();
    Widget onError(BuildContext _, Object _, StackTrace? _) =>
        label == null || label.isEmpty
        ? const Icon(AppIcons.missingImage)
        : Text(label);

    // Flutter's raster codec cannot decode SVG. Inspect only the path so
    // query parameters and fragments do not affect decoder selection.
    final isSvg = p.extension(uri.path).toLowerCase() == '.svg';
    final Widget Function() buildGraphic;
    if (uri.scheme == 'http' || uri.scheme == 'https') {
      buildGraphic = () => isSvg
          ? SvgPicture.network(
              uri.toString(),
              semanticsLabel: label,
              errorBuilder: onError,
            )
          : Image.network(
              uri.toString(),
              semanticLabel: label,
              errorBuilder: onError,
            );
    } else {
      final base = imageBasePath;
      if (base == null ||
          uri.hasScheme ||
          uri.hasAuthority ||
          uri.hasAbsolutePath) {
        return const SizedBox.shrink();
      }
      final path = p.joinAll([base, ...uri.pathSegments]);
      if (!p.isWithin(base, path)) return const SizedBox.shrink();
      final file = File(path);
      buildGraphic = () => isSvg
          ? SvgPicture.file(file, semanticsLabel: label, errorBuilder: onError)
          : Image.file(file, semanticLabel: label, errorBuilder: onError);
    }

    if (!zoomImages) return buildGraphic();
    final caption = label != null && label.isNotEmpty ? label : title?.trim();
    final hint =
        Localizations.of<AppLocalizations>(
          context,
          AppLocalizations,
        )?.viewFullImage ??
        'View full image';
    return Semantics(
      button: true,
      hint: hint,
      child: GestureDetector(
        onTap: () =>
            showImageLightbox(context, image: buildGraphic(), caption: caption),
        child: buildGraphic(),
      ),
    );
  }

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties
      ..add(IntProperty('dataLength', data.length, unit: ' chars'))
      ..add(FlagProperty('hasMath', value: data.contains(r'$'), ifTrue: 'math'))
      ..add(
        FlagProperty(
          'selectable',
          value: selectable,
          ifFalse: 'not selectable',
          defaultValue: true,
        ),
      )
      ..add(
        FlagProperty(
          'dense',
          value: dense,
          ifTrue: 'dense',
          defaultValue: false,
        ),
      )
      ..add(
        FlagProperty(
          'zoomImages',
          value: zoomImages,
          ifFalse: 'no image zoom',
          defaultValue: true,
        ),
      )
      ..add(StringProperty('imageBasePath', imageBasePath, defaultValue: null))
      ..add(ColorProperty('color', color, defaultValue: null));
  }
}

// CommonMark can leave the delimiters visible in Chinese prose such as
// 答案是**「偶数」**因为… . Match these boundaries within Markdown only,
// so code spans and fenced examples remain literal.
class _ChineseStrongSyntax extends md.InlineSyntax {
  _ChineseStrongSyntax()
    : super(
        r'(?<=[\u3400-\u9fff])\*\*([「『“《（【][^*\n]+?)\*\*'
        r'|\*\*([^*\n]+?[」』”》）】。，！？：；])\*\*(?=[\u3400-\u9fff])',
        startCharacter: 42,
      );

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final content = match[1] ?? match[2]!;
    parser.addNode(md.Element('strong', parser.document.parseInline(content)));
    return true;
  }
}

class _MathSyntax extends md.InlineSyntax {
  _MathSyntax()
    : super(r'\$\$([\s\S]+?)\$\$|\$([^\n$]+?)\$', startCharacter: 36);

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    parser.addNode(md.Element.text('math', match[0]!));
    return true;
  }
}

class _MathBuilder extends MarkdownElementBuilder {
  @override
  Widget visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    final raw = element.textContent;
    final display = raw.startsWith(r'$$');
    final n = display ? 2 : 1;
    final formula = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Math.tex(
        raw.substring(n, raw.length - n).trim(),
        mathStyle: display ? MathStyle.display : MathStyle.text,
        textStyle: parentStyle,
        onErrorFallback: (_) => Text(raw, style: parentStyle),
      ),
    );
    return Text.rich(
      WidgetSpan(
        alignment: PlaceholderAlignment.middle,
        child: display ? Center(child: formula) : formula,
      ),
    );
  }
}
