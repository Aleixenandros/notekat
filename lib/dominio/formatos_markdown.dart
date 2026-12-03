import 'dart:convert';

import 'package:markdown/markdown.dart' as md;

import 'nota.dart';

/// El Markdown de Notekat: el de GitHub con unos formatos propios y sin HTML.
/// Lo comparten la lectura, las casillas y la exportación.
abstract final class FormatosMarkdown {
  static List<md.InlineSyntax> get enLinea => [
    SintaxisEnlaceInterno(),
    SintaxisResaltado(),
    SintaxisSubrayado(),
    SintaxisSalto(),
  ];

  /// Los bloques de siempre menos el de HTML. Notekat no interpreta HTML, y
  /// con ese bloque una línea que empieza por una etiqueta se apartaba del
  /// texto: la lectura no la pintaba y cortaba ahí el párrafo, aunque fuera
  /// código escrito entre comillas invertidas.
  static const _bloques = <md.BlockSyntax>[
    md.EmptyBlockSyntax(),
    ComentarioOculto(),
    md.SetextHeaderSyntax(),
    md.HeaderSyntax(),
    md.CodeBlockSyntax(),
    md.BlockquoteSyntax(),
    md.HorizontalRuleSyntax(),
    md.UnorderedListSyntax(),
    md.OrderedListSyntax(),
    md.LinkReferenceDefinitionSyntax(),
    md.ParagraphSyntax(),
  ];

  /// El documento con el que se analiza una nota. Los [bloques] propios van
  /// delante de los demás, como en `md.Document`.
  static md.Document documento({Iterable<md.BlockSyntax> bloques = const []}) =>
      md.Document(
        blockSyntaxes: [
          ...bloques,
          ...md.ExtensionSet.gitHubFlavored.blockSyntaxes,
          ..._bloques,
        ],
        inlineSyntaxes: enLinea,
        extensionSet: md.ExtensionSet.gitHubFlavored,
        encodeHtml: false,
        withDefaultBlockSyntaxes: false,
      );

  static List<md.Node> analizar(
    String contenido, {
    Iterable<md.BlockSyntax> bloques = const [],
  }) =>
      documento(bloques: bloques)
          .parseLines(const LineSplitter().convert(contenido))
        ..removeWhere((nodo) => nodo is md.Text && nodo.text.isEmpty);
}

/// `<!-- … -->` en una línea propia: un comentario que no se ve en la lectura
/// ni sale al exportar.
class ComentarioOculto extends md.BlockSyntax {
  const ComentarioOculto();

  static final _inicio = RegExp(r'^ {0,3}<!--');
  static const _fin = '-->';

  @override
  RegExp get pattern => _inicio;

  /// En mitad de un párrafo es texto: no parte en dos el código que lo lleva.
  @override
  bool canEndBlock(md.BlockParser parser) => false;

  /// Sin cierre no es un comentario: escondería el resto de la nota.
  @override
  bool canParse(md.BlockParser parser) {
    if (!_inicio.hasMatch(parser.current.content)) return false;
    for (var i = 0; ; i++) {
      final linea = parser.peek(i);
      if (linea == null) return false;
      if (linea.content.contains(_fin)) return true;
    }
  }

  @override
  md.Node parse(md.BlockParser parser) {
    var cerrado = false;
    while (!cerrado && !parser.isDone) {
      cerrado = parser.current.content.contains(_fin);
      parser.advance();
    }
    return md.Text('');
  }
}

/// `<br>`, para saltar de línea donde Markdown no deja, como en una tabla.
class SintaxisSalto extends md.InlineSyntax {
  SintaxisSalto() : super(r'<br\s*/?>', caseSensitive: false);

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    parser.addNode(md.Element.empty('br'));
    return true;
  }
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
