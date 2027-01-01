import 'dart:convert';

import 'package:ezp/ezp.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:path/path.dart' as p;

/// Shared by the renderer and backup checks so literal examples, math and
/// remote URLs do not create dependencies on local package files.
abstract final class QuestionMarkdown {
  static List<md.InlineSyntax> inlineSyntaxes() => [
    _ChineseStrongSyntax(),
    _MathSyntax(),
  ];

  static String? localImageName(Uri uri) {
    if (uri.hasScheme || uri.hasAuthority || uri.hasAbsolutePath) return null;
    try {
      return EzpReader.normalizeEntryName(p.posix.joinAll(uri.pathSegments));
    } on FormatException {
      return null;
    }
  }

  static Iterable<String> localImages(String text) sync* {
    if (!text.contains('![')) return;
    // Match flutter_markdown_plus' MarkdownBody defaults.
    final document = md.Document(
      inlineSyntaxes: inlineSyntaxes(),
      extensionSet: md.ExtensionSet.gitHubFlavored,
      encodeHtml: false,
    );
    final nodes = document.parseLines(const LineSplitter().convert(text));
    while (nodes.isNotEmpty) {
      final node = nodes.removeLast();
      if (node is! md.Element) continue;
      if (node.children case final children?) nodes.addAll(children);
      final source = node.attributes['src'];
      if (node.tag != 'img' || source == null) continue;
      // The renderer strips its optional #WIDTHxHEIGHT suffix before parsing.
      final uri = Uri.tryParse(source.split('#').first);
      if (uri == null) continue;
      final path = localImageName(uri);
      if (path != null) yield path;
    }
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
