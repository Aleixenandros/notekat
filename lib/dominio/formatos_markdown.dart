import 'package:markdown/markdown.dart' as md;
import 'package:yaml/yaml.dart';

import 'aviso_destacado.dart';
import 'color_resaltado.dart';
import 'destino_enlace.dart';
import 'nota.dart';

/// Dónde empieza, en el texto de la nota, cada título que se analiza.
final _inicios = Expando<int>();

/// Dónde empieza cada definición de nota al pie y dónde sigue el texto tras
/// ella; sin siguiente, llega al final de la nota.
final _definiciones = Expando<({int inicio, int? fin})>();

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
    NotaIncrustada(),
    CabeceraYaml(),
    _TituloSubrayado(),
    _TituloConAlmohadillas(),
    md.CodeBlockSyntax(),
    CitaOAviso(),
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
          // Desde markdown 7.4 este conjunto trae su propio subrayado: se
          // pone en su sitio el de aquí, que anota dónde empieza.
          for (final bloque in md.ExtensionSet.gitHubFlavored.blockSyntaxes)
            switch (bloque) {
              md.SetextHeaderSyntax() => const _TituloSubrayado(),
              md.FootnoteDefSyntax() => const _DefinicionPie(),
              _ => bloque,
            },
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
      documento(bloques: bloques).parseLineList(_lineas(contenido))
        ..removeWhere((nodo) => nodo is md.Text && nodo.text.isEmpty);

  /// Solo los bloques de [contenido], sin analizar el texto de dentro de
  /// cada uno, que es lo que más cuesta. Basta para lo que depende de cómo
  /// está repartida la nota: listas, casillas, títulos. Las notas al pie
  /// quedan donde se escribieron: recolocarlas pide el análisis entero.
  static List<md.Node> analizarBloques(
    String contenido, {
    Iterable<md.BlockSyntax> bloques = const [],
  }) => md.BlockParser(
    _lineas(contenido),
    documento(bloques: bloques),
  ).parseLines();

  /// Los títulos de [contenido], con dónde empieza cada uno: los escritos
  /// con «#» y los subrayados con «=» o «-». Salen del mismo análisis que la
  /// lectura, así que el índice, los enlaces a una sección y las notas
  /// incrustadas ven los que ella pinta, y no los del código, una línea
  /// divisoria o una tabla. Los de dentro de una cita o una lista no parten
  /// la nota en secciones y no cuentan.
  static List<Encabezado> encabezados(String contenido) => [
    for (final nodo in md.BlockParser(
      _lineas(contenido),
      documento(),
    ).parseLines())
      if (_inicios[nodo] case final inicio?)
        // Uno subrayado puede ocupar varias líneas.
        if (nodo.textContent.replaceAll(RegExp(r'\s*\n\s*'), ' ').trim()
            case final texto when texto.isNotEmpty)
          (
            text: texto,
            level: int.parse((nodo as md.Element).tag.substring(1)),
            offset: inicio,
          ),
  ];

  /// Dónde empieza, en el texto analizado, el título [nodo]: uno de los que
  /// da [encabezados]. Nulo si no lo es, como los de una cita o una lista.
  static int? inicioTitulo(md.Node nodo) => _inicios[nodo];

  /// El tramo de [contenido] que ocupa cada definición de nota al pie
  /// (`[^1]: texto`, con las líneas que la continúan), en el orden en que
  /// están escritas. Sirve para llevarlas con una sección que las llama y
  /// las tiene definidas fuera, como al final de la nota.
  static List<({int inicio, int fin})> definicionesPie(String contenido) => [
    for (final nodo in md.BlockParser(
      _lineas(contenido),
      documento(),
    ).parseLines())
      if (_definiciones[nodo] case final tramo?)
        (inicio: tramo.inicio, fin: tramo.fin ?? contenido.length),
  ];

  /// Las líneas de [contenido], cada una con su posición en él.
  static List<md.Line> _lineas(String contenido) {
    final lineas = <md.Line>[];
    var inicio = 0;
    for (final salto in RegExp(r'\r\n?|\n').allMatches(contenido)) {
      lineas.add(_Linea(contenido.substring(inicio, salto.start), inicio));
      inicio = salto.end;
    }
    if (inicio < contenido.length) {
      lineas.add(_Linea(contenido.substring(inicio), inicio));
    }
    return lineas;
  }
}

class _Linea extends md.Line {
  _Linea(super.content, this.inicio);

  final int inicio;
}

/// `# Título`, anotando dónde empieza.
class _TituloConAlmohadillas extends md.HeaderSyntax {
  const _TituloConAlmohadillas();

  @override
  md.Node parse(md.BlockParser parser) {
    final linea = parser.current;
    final titulo = super.parse(parser);
    if (linea is _Linea) _inicios[titulo] = linea.inicio;
    return titulo;
  }
}

/// Un título subrayado con «=» o con «-», anotando dónde empieza su texto.
class _TituloSubrayado extends md.SetextHeaderSyntax {
  const _TituloSubrayado();

  @override
  md.Node? parse(md.BlockParser parser) {
    final primera = parser.linesToConsume.first;
    final titulo = super.parse(parser);
    if (titulo != null && primera is _Linea) _inicios[titulo] = primera.inicio;
    return titulo;
  }
}

/// `[^1]: texto`, anotando el tramo de la nota que ocupa.
class _DefinicionPie extends md.FootnoteDefSyntax {
  const _DefinicionPie();

  @override
  md.Node? parse(md.BlockParser parser) {
    final primera = parser.current;
    final definicion = super.parse(parser);
    if (definicion != null && primera is _Linea) {
      final siguiente = parser.isDone ? null : parser.current;
      _definiciones[definicion] = (
        inicio: primera.inicio,
        fin: siguiente is _Linea ? siguiente.inicio : null,
      );
    }
    return definicion;
  }
}

/// Una cabecera YAML al principio de la nota, como la que traen las de otros
/// programas: `---`, unas claves con su valor y `---`. Se lee como un bloque
/// de código; sin esto, los guiones de cierre subrayaban la última clave y la
/// convertían en un título.
class CabeceraYaml extends md.BlockSyntax {
  const CabeceraYaml();

  static final _guiones = RegExp(r'^---[ \t]*$');
  static final _clave = RegExp(
    r'''^[\p{L}\p{N}_"'][^:]*:(?:[ \t]|$)''',
    unicode: true,
  );

  @override
  RegExp get pattern => _guiones;

  @override
  bool canParse(md.BlockParser parser) => _claves(parser) != null;

  /// Las líneas de entre los guiones; nulo si no es una cabecera.
  static List<String>? _claves(md.BlockParser parser) {
    final primera = parser.current;
    // Una nota puede empezar por una línea divisoria: solo se mira lo que
    // sigue si empieza como una clave.
    if (primera is! _Linea ||
        primera.inicio != 0 ||
        !_guiones.hasMatch(primera.content) ||
        !_clave.hasMatch(parser.next?.content ?? '')) {
      return null;
    }
    final claves = <String>[];
    for (var i = 1; ; i++) {
      final linea = parser.peek(i);
      if (linea == null) return null;
      if (_guiones.hasMatch(linea.content)) break;
      claves.add(linea.content);
    }
    try {
      return loadYaml(claves.join('\n')) is Map ? claves : null;
    } on FormatException {
      return null;
    }
  }

  @override
  md.Node parse(md.BlockParser parser) {
    final claves = _claves(parser)!;
    for (var i = 0; i < claves.length + 2; i++) {
      parser.advance();
    }
    final codigo = md.Element.text('code', '${claves.join('\n')}\n')
      ..attributes['class'] = 'language-yaml';
    return md.Element('pre', [codigo]);
  }
}

/// `![[Nota]]` o `![[Nota#Sección]]` en una línea propia: otra nota, o una
/// sección suya, dentro de esta. Lleva dentro el enlace, que es lo que queda
/// donde no se puede incrustar, como al exportar.
class NotaIncrustada extends md.BlockSyntax {
  const NotaIncrustada();

  static const etiqueta = 'incrustada';
  static final _linea = RegExp(r'^ {0,3}!\[\[([^\]\n]+)\]\]\s*$');

  @override
  RegExp get pattern => _linea;

  @override
  md.Node parse(md.BlockParser parser) {
    final partes = _linea.firstMatch(parser.current.content)![1]!.split('|');
    parser.advance();
    final destino = partes.first.trim();
    final texto = partes.length > 1 ? partes.sublist(1).join('|').trim() : '';
    final enlace = md.Element.text('a', texto.isEmpty ? destino : texto)
      ..attributes['href'] = 'notekat:${Uri.encodeComponent(destino)}';
    return md.Element(etiqueta, [enlace])..attributes['destino'] = destino;
  }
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

/// `==texto==`, y `==🔴texto==` para resaltarlo en otro color.
class SintaxisResaltado extends md.DelimiterSyntax {
  SintaxisResaltado()
    : super(
        '==+',
        requiresDelimiterRun: true,
        startCharacter: 0x3D,
        tags: [md.DelimiterTag('mark', 2)],
      );

  @override
  Iterable<md.Node>? close(
    md.InlineParser parser,
    md.Delimiter opener,
    md.Delimiter closer, {
    required String tag,
    required List<md.Node> Function() getChildren,
  }) {
    final hijos = getChildren();
    final elemento = md.Element(tag, hijos);
    final primero = hijos.firstOrNull;
    if (primero is md.Text) {
      final color = ColorResaltado.en(primero.text);
      // El círculo solo, sin nada que resaltar, es texto.
      if (color != null && elemento.textContent != color.signo) {
        hijos[0] = md.Text(primero.text.substring(color.signo.length));
        elemento.attributes['class'] = color.name;
      }
    }
    return [elemento];
  }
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

/// Los enlaces que el Markdown pone en las notas al pie: `#fn-ID` en cada
/// llamada y `#fnref-ID` (o `#fnref-ID-2` para la segunda llamada) en la
/// flecha que vuelve.
abstract final class NotasAlPie {
  static bool esEnlace(String href) =>
      href.startsWith('#fn-') || href.startsWith('#fnref-');

  static final _repeticion = RegExp(r'^(.*)-(\d+)$');

  /// El enlace al que lleva [href]: el de vuelta de la nota o la llamada
  /// correspondiente. [porDestino] reúne los enlaces de cada destino en el
  /// orden del texto.
  static T? destino<T>(String href, Map<String, List<T>> porDestino) {
    if (href.startsWith('#fn-')) {
      return porDestino['#fnref-${href.substring(4)}']?.firstOrNull;
    }
    if (!href.startsWith('#fnref-')) return null;
    final id = href.substring(7);
    if (porDestino['#fn-$id']?.firstOrNull case final llamada?) return llamada;
    final repetida = _repeticion.firstMatch(id);
    if (repetida == null) return null;
    return porDestino['#fn-${repetida[1]}']?.elementAtOrNull(
      int.parse(repetida[2]!) - 1,
    );
  }
}
