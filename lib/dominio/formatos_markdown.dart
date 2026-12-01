import 'package:markdown/markdown.dart' as md;

import 'nota.dart';

/// Formatos en línea que Notekat añade al Markdown de GitHub. Los comparten la
/// lectura, las casillas y la exportación.
abstract final class FormatosMarkdown {
  static List<md.InlineSyntax> get enLinea => [
    SintaxisEnlaceInterno(),
    SintaxisResaltado(),
    SintaxisSubrayado(),
  ];
}

/// `==texto==`.
class SintaxisResaltado extends md.DelimiterSyntax {
  SintaxisResaltado()
    : super(
        '==+',
        requiresDelimiterRun: true,
        startCharacter: 0x3D,
        tags: [md.DelimiterTag('mark', 2)],
      );
}

/// `<u>texto</u>`, porque Markdown no tiene subrayado.
class SintaxisSubrayado extends md.InlineSyntax {
  SintaxisSubrayado() : super(r'<u>([^\n]+?)</u>', caseSensitive: false);

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    parser.addNode(md.Element('u', parser.document.parseInline(match[1]!)));
    return true;
  }
}
