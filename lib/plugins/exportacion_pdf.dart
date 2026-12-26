import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/rendering.dart' show Matrix4;
import 'package:flutter/services.dart' show rootBundle;
import 'package:markdown/markdown.dart' as md;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pdf;

import '../dominio/adjunto.dart';
import '../dominio/color_resaltado.dart';
import '../dominio/coloreado_codigo.dart';
import '../dominio/destino_enlace.dart';
import '../dominio/formatos_markdown.dart';
import '../idiomas/gestor_idiomas.dart';
import 'diagrama_exportado.dart';
import 'incrustaciones_exportacion.dart';

/// Las fuentes del PDF, leídas de los recursos una sola vez por sesión.
///
/// Inter y JetBrains Mono son fuentes variables, y el paquete `pdf` solo usa
/// su instancia por defecto, la normal. En `recursos/fuentes` no hay variantes
/// estáticas, así que la negrita y la cursiva se sintetizan al dibujar: véase
/// [PalabraSintetica].
class FuentesPdf {
  FuentesPdf._(this._texto, this._mono, this._parser)
    : descenso = _parser.descent / _parser.unitsPerEm;

  final ByteData _texto;
  final ByteData _mono;
  final TtfParser _parser;

  /// Descenso de Inter en proporción al tamaño de la letra (negativo).
  final double descenso;

  static const rutaTexto = 'recursos/fuentes/Inter.ttf';
  static const rutaMono = 'recursos/fuentes/JetBrainsMono.ttf';

  /// Cómo se lee un recurso. Las pruebas lo sustituyen para contar lecturas.
  @visibleForTesting
  static Future<ByteData> Function(String ruta) leer = rootBundle.load;

  static Future<FuentesPdf>? _cargando;

  /// Si la lectura falla, la siguiente exportación vuelve a intentarlo.
  static Future<FuentesPdf> obtener() async {
    final cargando = _cargando ??= _cargar();
    try {
      return await cargando;
    } catch (_) {
      if (identical(_cargando, cargando)) _cargando = null;
      rethrow;
    }
  }

  static Future<FuentesPdf> _cargar() async {
    final texto = await leer(rutaTexto);
    final mono = await leer(rutaMono);
    return FuentesPdf._(texto, mono, TtfParser(texto));
  }

  @visibleForTesting
  static void olvidar() => _cargando = null;

  /// Un objeto nuevo en cada documento: el paquete ata cada fuente al último
  /// documento que la usó. Los bytes son los mismos.
  pdf.Font get texto => pdf.Font.ttf(_texto);
  pdf.Font get mono => pdf.Font.ttf(_mono);

  /// Si Inter tiene todos los caracteres de [palabra]. Los que no, como los
  /// emoticonos, se dejan al texto normal, que los resuelve como siempre.
  bool admite(String palabra) =>
      palabra.runes.every(_parser.charToGlyphIndexMap.containsKey);
}

/// Una palabra en negrita o cursiva dibujada con la fuente normal. La negrita
/// se engruesa con un trazo del color del texto y la cursiva se inclina unos
/// 11°, como hacen los lectores de PDF cuando falta la variante. El texto
/// sigue siendo texto: se puede buscar y copiar.
class PalabraSintetica extends pdf.Widget {
  PalabraSintetica(
    this.texto,
    this.estilo, {
    this.negrita = false,
    this.cursiva = false,
  });

  final String texto;

  /// Ha de llevar fuente, tamaño y color.
  final pdf.TextStyle estilo;
  final bool negrita;
  final bool cursiva;

  /// Tangente de la inclinación de la cursiva.
  static const inclinacion = .2;

  double get _grosor => negrita ? estilo.fontSize! * .05 : 0;

  @override
  void layout(
    pdf.Context context,
    pdf.BoxConstraints constraints, {
    bool parentUsesSize = false,
  }) {
    final fuente = estilo.font!.getFont(context);
    final tamano = estilo.fontSize!;
    box = PdfRect(
      0,
      0,
      fuente.stringMetrics(texto).advanceWidth * tamano + _grosor,
      (fuente.ascent - fuente.descent) * tamano,
    );
  }

  @override
  void paint(pdf.Context context) {
    super.paint(context);
    final fuente = estilo.font!.getFont(context);
    final tamano = estilo.fontSize!;
    final color = estilo.color ?? PdfColors.black;
    final linea = box!.bottom - fuente.descent * tamano;
    final lienzo = context.canvas
      ..saveContext()
      ..setFillColor(color);
    if (cursiva) {
      // Inclina respecto a la línea base: x' = x + k·(y − base).
      lienzo.setTransform(
        Matrix4.identity()
          ..setEntry(0, 1, inclinacion)
          ..setEntry(0, 3, -inclinacion * linea),
      );
    }
    if (negrita) {
      lienzo
        ..setStrokeColor(color)
        ..setLineWidth(_grosor)
        ..setLineJoin(PdfLineJoin.round);
    }
    lienzo
      ..drawString(
        fuente,
        tamano,
        texto,
        box!.left + _grosor / 2,
        linea,
        mode: negrita
            ? PdfTextRenderingMode.fillAndStroke
            : PdfTextRenderingMode.fill,
      )
      ..restoreContext();
  }
}

/// El formato en línea que se va acumulando al recorrer el Markdown.
class _Formato {
  const _Formato({
    this.tamano = MaquetaPdf.tamano,
    this.negrita = false,
    this.cursiva = false,
    this.codigo = false,
    this.tachado = false,
    this.subrayado = false,
    this.resaltado,
    this.color = PdfColors.black,
    this.enlace,
  });

  final double tamano;
  final bool negrita;
  final bool cursiva;
  final bool codigo;
  final bool tachado;
  final bool subrayado;

  /// El fondo del texto resaltado.
  final PdfColor? resaltado;
  final PdfColor color;
  final pdf.AnnotationBuilder? enlace;

  _Formato con({
    double? tamano,
    bool? negrita,
    bool? cursiva,
    bool? codigo,
    bool? tachado,
    bool? subrayado,
    PdfColor? resaltado,
    PdfColor? color,
    pdf.AnnotationBuilder? enlace,
  }) => _Formato(
    tamano: tamano ?? this.tamano,
    negrita: negrita ?? this.negrita,
    cursiva: cursiva ?? this.cursiva,
    codigo: codigo ?? this.codigo,
    tachado: tachado ?? this.tachado,
    subrayado: subrayado ?? this.subrayado,
    resaltado: resaltado ?? this.resaltado,
    color: color ?? this.color,
    enlace: enlace ?? this.enlace,
  );
}

/// Convierte el Markdown de las notas en widgets del paquete `pdf`, con el
/// formato en línea, las listas anidadas, las casillas y las imágenes
/// adjuntas que se pueden imprimir.
class MaquetaPdf {
  MaquetaPdf({
    required this.fuentes,
    required this.texto,
    required this.mono,
    required this.adjuntos,
    required this.anclas,
    required this.altoImagen,
    this.plan,
  });

  final FuentesPdf fuentes;
  final pdf.Font texto;
  final pdf.Font mono;

  /// Los adjuntos de las notas, por identificador.
  final Map<String, Adjunto> adjuntos;

  /// Título en minúsculas → nombre del ancla de cada nota del documento.
  final Map<String, String> anclas;

  /// Lo más alto que se dibuja una imagen, para que quepa en una página.
  final double altoImagen;

  /// Con él, el documento lleva dentro el contenido de sus notas
  /// incrustadas; sin él, cada una queda como un enlace.
  final PlanIncrustaciones? plan;

  /// La nota, o la incrustada, que se está maquetando con [contenido].
  ContenidoExportado? _actual;

  /// Adjuntos que han quedado dentro del documento como imagen.
  final incrustados = <String>{};
  final _imagenes = <String, pdf.ImageProvider?>{};

  static const tamano = 11.0;
  static const acento = PdfColor.fromInt(0xFF7051B8);
  static const _sangria = 16.0;

  /// Deja el texto de un diagrama al tamaño del de la nota.
  static const _escalaDiagrama = tamano / Medidas.letra;
  static const _tamanosTitulo = [20.0, 17.0, 15.0, 13.0, 12.0, 11.0];

  static String anclaDe(String id) => 'nota-$id';

  /// Los formatos que el paquete `pdf` incrusta sin convertir.
  static bool esImprimible(Adjunto adjunto) =>
      const {'image/png', 'image/jpeg'}.contains(adjunto.tipoMime);

  /// Identificador del adjunto que muestra [nodo] si es una imagen adjunta.
  static String? idImagen(md.Node nodo) {
    if (nodo is! md.Element || nodo.tag != 'img') return null;
    final origen = nodo.attributes['src'] ?? '';
    return origen.startsWith('adjunto:') ? Adjunto.idDeEnlace(origen) : null;
  }

  static const _bloquesMarkdown = {
    'p',
    'ul',
    'ol',
    'pre',
    'blockquote',
    'table',
    'hr',
    'h1',
    'h2',
    'h3',
    'h4',
    'h5',
    'h6',
  };

  /// Separa un elemento de lista en su primera línea y los bloques que
  /// cuelgan de él, como una lista anidada. Con [incrustadas], una
  /// `![[Nota]]` es uno de esos bloques y no un enlace más de la línea.
  static (List<md.Node>, List<md.Node>) partirElemento(
    md.Element elemento, {
    bool incrustadas = false,
  }) {
    final hijos = [...?elemento.children];
    if (hijos.firstOrNull case final md.Element primero
        when primero.tag == 'p') {
      return ([...?primero.children], hijos.sublist(1));
    }
    final corte = hijos.indexWhere(
      (hijo) =>
          hijo is md.Element &&
          (_bloquesMarkdown.contains(hijo.tag) ||
              incrustadas && hijo.tag == NotaIncrustada.etiqueta),
    );
    return corte < 0
        ? (hijos, <md.Node>[])
        : (hijos.sublist(0, corte), hijos.sublist(corte));
  }

  /// Adjuntos que irán dentro del PDF como imagen, sin maquetarlo: sigue los
  /// mismos pasos que [bloques]. Así el menú sabe de antemano si el PDF
  /// necesitará un ZIP.
  static Set<String> imagenesIncrustables(List<md.Node> nodos) {
    final ids = <String>{};
    void enLinea(Iterable<md.Node> linea) {
      for (final nodo in linea) {
        if (idImagen(nodo) case final id?) ids.add(id);
      }
    }

    void recorrer(Iterable<md.Node> nodos) {
      for (final nodo in nodos) {
        if (nodo is! md.Element) continue;
        switch (nodo.tag) {
          case 'ul' || 'ol':
            for (final elemento
                in (nodo.children ?? const <md.Node>[])
                    .whereType<md.Element>()) {
              final (linea, resto) = partirElemento(elemento);
              enLinea(linea);
              recorrer(resto);
            }
          case 'blockquote' || 'section':
            recorrer(nodo.children ?? const []);
          case 'pre' || 'table' || 'hr':
            break;
          default:
            if (!RegExp(r'^h[1-6]$').hasMatch(nodo.tag)) {
              enLinea(nodo.children ?? const []);
            }
        }
      }
    }

    recorrer(nodos);
    return ids;
  }

  pdf.TextStyle _estilo(_Formato formato) => pdf.TextStyle(
    font: formato.codigo ? mono : texto,
    fontSize: formato.codigo ? formato.tamano * .88 : formato.tamano,
    color: formato.color,
    lineSpacing: formato.tamano * .36,
    decoration: pdf.TextDecoration.combine([
      if (formato.tachado) pdf.TextDecoration.lineThrough,
      if (formato.subrayado) pdf.TextDecoration.underline,
    ]),
    background: formato.resaltado != null
        ? pdf.BoxDecoration(color: formato.resaltado)
        : formato.codigo
        ? const pdf.BoxDecoration(color: PdfColors.grey200)
        : null,
  );

  pdf.Widget _parrafoTexto(List<pdf.InlineSpan> partes) => pdf.RichText(
    text: pdf.TextSpan(children: partes),
    overflow: pdf.TextOverflow.span,
  );

  /// El título de la nota, con el ancla a la que llevan sus enlaces internos.
  pdf.Widget titulo(String id, String? titulo) => pdf.Anchor(
    name: anclaDe(id),
    child: titulo == null
        ? pdf.SizedBox()
        : _parrafoTexto([
            ..._texto(titulo, const _Formato(tamano: 25, negrita: true)),
          ]),
  );

  List<pdf.Widget> bloques(List<md.Node> nodos, {double sangria = 0}) => [
    for (final nodo in nodos) ..._bloque(nodo, sangria),
  ];

  /// Los bloques de una nota, o de una incrustada, de [plan]: sus títulos
  /// llevan ancla y sus enlaces se resuelven desde ella. La lista se monta
  /// entera antes de volver, así que [_actual] vale mientras dura.
  List<pdf.Widget> contenido(ContenidoExportado contenido) {
    final anterior = _actual;
    _actual = contenido;
    try {
      return bloques(contenido.nodos);
    } finally {
      _actual = anterior;
    }
  }

  /// Los mismos colores que la lectura con el tema claro.
  static const _coloresCodigo = {
    TipoFicha.palabraClave: PdfColor.fromInt(0xFFCF222E),
    TipoFicha.literal: PdfColor.fromInt(0xFF0550AE),
    TipoFicha.cadena: PdfColor.fromInt(0xFF0A3069),
    TipoFicha.numero: PdfColor.fromInt(0xFF0550AE),
    TipoFicha.comentario: PdfColor.fromInt(0xFF6E7781),
    TipoFicha.funcion: PdfColor.fromInt(0xFF8250DF),
    TipoFicha.tipo: PdfColor.fromInt(0xFF953800),
    TipoFicha.propiedad: PdfColor.fromInt(0xFF0550AE),
    TipoFicha.etiqueta: PdfColor.fromInt(0xFF116329),
  };

  /// El código de [bloque] en líneas, cada una con sus trozos de color. Se
  /// lee entero antes de partirlo: un comentario puede ocupar varias.
  static List<List<pdf.InlineSpan>> _lineasCodigo(md.Element bloque) {
    final codigo = bloque.textContent
        .replaceFirst(RegExp(r'\n$'), '')
        .replaceAll('\t', '    ');
    final clase = (bloque.children ?? const <md.Node>[])
        .whereType<md.Element>()
        .firstOrNull
        ?.attributes['class'];
    final lineas = [<pdf.InlineSpan>[]];
    for (final ficha in ColoreadoCodigo.fichas(
      codigo,
      ColoreadoCodigo.lenguaje(clase),
    )) {
      final color = _coloresCodigo[ficha.tipo];
      for (final (indice, trozo) in ficha.texto.split('\n').indexed) {
        if (indice > 0) lineas.add([]);
        if (trozo.isEmpty) continue;
        lineas.last.add(
          pdf.TextSpan(
            text: trozo,
            style: color == null ? null : pdf.TextStyle(color: color),
          ),
        );
      }
    }
    return lineas;
  }

  List<pdf.Widget> _bloque(md.Node nodo, double sangria) {
    pdf.Widget sangrar(pdf.Widget widget) => sangria == 0
        ? widget
        : pdf.Padding(
            padding: pdf.EdgeInsets.only(left: sangria),
            child: widget,
          );
    if (nodo is! md.Element) {
      return [
        ..._parrafo([nodo], const _Formato()).map(sangrar),
        pdf.SizedBox(height: 8),
      ];
    }
    final hijos = nodo.children ?? const <md.Node>[];
    if (RegExp(r'^h[1-6]$').hasMatch(nodo.tag)) {
      final nivel = int.parse(nodo.tag.substring(1)) - 1;
      final titulo = pdf.Header(
        level: math.min(nivel, 5),
        text: nodo.textContent,
        child: _parrafoTexto(
          _enLinea(
            hijos,
            _Formato(tamano: _tamanosTitulo[nivel], negrita: true),
          ),
        ),
      );
      // Adonde llevan los enlaces a esta sección.
      final ancla = _actual?.anclaTitulo(nodo);
      return [
        sangrar(
          ancla == null
              ? titulo
              : pdf.Anchor(name: anclaDe(ancla), child: titulo),
        ),
      ];
    }
    switch (nodo.tag) {
      case NotaIncrustada.etiqueta when _actual != null:
        return _incrustada(nodo, sangria);
      case 'ul' || 'ol':
        return _lista(nodo, sangria);
      case 'pre':
        if (diagramaDe(nodo) case final dibujo?) {
          return [
            sangrar(
              pdf.SvgImage(
                svg: PinturaDiagrama.svg(dibujo),
                width: dibujo.ancho * _escalaDiagrama,
                height: math.min(dibujo.alto * _escalaDiagrama, altoImagen),
                customFontLookup: (_, _, _) => texto,
              ),
            ),
            pdf.SizedBox(height: 10),
          ];
        }
        final lineas = _lineasCodigo(nodo);
        return [
          for (final (indice, linea) in lineas.indexed)
            sangrar(
              pdf.Container(
                width: double.infinity,
                color: PdfColors.grey100,
                padding: pdf.EdgeInsets.fromLTRB(
                  8,
                  indice == 0 ? 6 : 0,
                  8,
                  indice == lineas.length - 1 ? 6 : 0,
                ),
                child: pdf.RichText(
                  text: pdf.TextSpan(
                    style: pdf.TextStyle(
                      font: mono,
                      fontSize: 9,
                      lineSpacing: 2,
                    ),
                    children: linea.isEmpty
                        ? const [pdf.TextSpan(text: ' ')]
                        : linea,
                  ),
                ),
              ),
            ),
          pdf.SizedBox(height: 10),
        ];
      case 'blockquote':
        return [
          for (final widget in bloques(hijos))
            pdf.Container(
              margin: pdf.EdgeInsets.only(left: sangria),
              padding: const pdf.EdgeInsets.only(left: 10),
              decoration: const pdf.BoxDecoration(
                border: pdf.Border(
                  left: pdf.BorderSide(color: PdfColors.grey400, width: 2),
                ),
              ),
              child: widget,
            ),
        ];
      case 'table':
        return [sangrar(_tabla(nodo)), pdf.SizedBox(height: 10)];
      // Las notas al pie, tras una línea y con su número.
      case 'section':
        return [
          pdf.SizedBox(height: 6),
          sangrar(pdf.Divider(color: PdfColors.grey400)),
          ...bloques(hijos, sangria: sangria),
        ];
      case 'hr':
        return [pdf.Divider(color: PdfColors.grey400)];
      default:
        return [
          ..._parrafo(hijos, const _Formato()).map(sangrar),
          pdf.SizedBox(height: 8),
        ];
    }
  }

  /// `![[Nota]]` con el contenido incluido: su título y sus bloques tras una
  /// línea del color de los enlaces, como el recuadro de la lectura. Cada
  /// bloque lleva la suya, para que el contenido pueda pasar de página. La
  /// que no entra queda como su enlace y el porqué; la que ya está más
  /// arriba, como un enlace que vuelve a ella.
  List<pdf.Widget> _incrustada(md.Element nodo, double sangria) {
    final incrustacion = plan?.de(nodo);
    final dentro = incrustacion?.contenido;
    const tenue = _Formato(color: PdfColors.grey700);
    if (incrustacion == null || dentro == null) {
      final vuelta = incrustacion?.ancla;
      final aviso = incrustacion?.aviso;
      return [
        pdf.Padding(
          padding: pdf.EdgeInsets.only(left: sangria),
          child: _parrafoTexto([
            if (vuelta == null)
              ..._enLinea(nodo.children ?? const [], const _Formato())
            else
              ..._texto(
                nodo.textContent,
                _Formato(
                  color: acento,
                  enlace: pdf.AnnotationLink(anclaDe(vuelta)),
                ),
              ),
            if (aviso != null) ..._texto(' · $aviso', tenue),
          ]),
        ),
        pdf.SizedBox(height: 8),
      ];
    }
    return [
      for (final bloque in [
        pdf.Anchor(
          name: anclaDe(dentro.ancla),
          child: _parrafoTexto([
            ..._texto(
              incrustacion.titulo,
              const _Formato(tamano: 9.5, negrita: true, color: acento),
            ),
          ]),
        ),
        pdf.SizedBox(height: 6),
        if (dentro.vacio)
          _parrafoTexto([..._texto(t('La nota está vacía.'), tenue)])
        else
          ...contenido(dentro),
      ])
        pdf.Container(
          margin: pdf.EdgeInsets.only(left: sangria),
          padding: const pdf.EdgeInsets.only(left: 10),
          decoration: const pdf.BoxDecoration(
            border: pdf.Border(left: pdf.BorderSide(color: acento, width: 2)),
          ),
          child: bloque,
        ),
      pdf.SizedBox(height: 8),
    ];
  }

  /// Texto e imágenes de un párrafo: cada imagen adjunta corta el texto y
  /// ocupa su propia línea.
  List<pdf.Widget> _parrafo(List<md.Node> nodos, _Formato formato) {
    final resultado = <pdf.Widget>[];
    var pendientes = <md.Node>[];
    void volcar() {
      final vacio = pendientes.every(
        (nodo) =>
            (nodo is md.Text && nodo.text.trim().isEmpty) ||
            (nodo is md.Element && nodo.tag == 'br'),
      );
      if (!vacio) resultado.add(_parrafoTexto(_enLinea(pendientes, formato)));
      pendientes = [];
    }

    for (final nodo in nodos) {
      final id = idImagen(nodo);
      final imagen = id == null ? null : _imagenAdjunta(id);
      if (imagen == null) {
        pendientes.add(nodo);
        continue;
      }
      volcar();
      incrustados.add(id!);
      resultado.add(_imagen(imagen));
    }
    volcar();
    return resultado;
  }

  pdf.ImageProvider? _imagenAdjunta(String id) => _imagenes.putIfAbsent(id, () {
    final adjunto = adjuntos[id];
    if (adjunto == null || !esImprimible(adjunto)) return null;
    try {
      return pdf.MemoryImage(adjunto.bytes);
    } catch (_) {
      // Dañada o sin cabecera reconocible: aparece por su nombre.
      return null;
    }
  });

  /// A su tamaño a 96 ppp, sin pasar del ancho de la página ni de
  /// [altoImagen].
  pdf.Widget _imagen(pdf.ImageProvider imagen) => pdf.Padding(
    padding: const pdf.EdgeInsets.symmetric(vertical: 6),
    child: pdf.Row(
      children: [
        pdf.Flexible(
          child: pdf.ConstrainedBox(
            constraints: pdf.BoxConstraints(
              maxWidth: (imagen.width ?? 1) * .75,
              maxHeight: math.min((imagen.height ?? 1) * .75, altoImagen),
            ),
            child: pdf.Image(imagen),
          ),
        ),
      ],
    ),
  );

  List<pdf.Widget> _lista(md.Element lista, double sangria) {
    final ordenada = lista.tag == 'ol';
    var numero = int.tryParse(lista.attributes['start'] ?? '') ?? 1;
    final nivel = (sangria / _sangria).round();
    final ancho = ordenada ? _sangria + 6 : _sangria;
    final resultado = <pdf.Widget>[];
    for (final elemento
        in (lista.children ?? const <md.Node>[]).whereType<md.Element>()) {
      final (linea, resto) = partirElemento(
        elemento,
        incrustadas: _actual != null,
      );
      bool? marcada;
      if (linea.firstOrNull case final md.Element primero
          when primero.tag == 'input') {
        marcada = primero.attributes.containsKey('checked');
        linea.removeAt(0);
      }
      // La fila deja la casilla a su tamaño, sin estirarla al de la columna.
      final marca = marcada != null
          ? pdf.Row(
              children: [
                pdf.Padding(
                  padding: const pdf.EdgeInsets.only(top: 2.5),
                  child: _casilla(marcada, tamano * .8),
                ),
              ],
            )
          : pdf.Text(
              ordenada
                  ? '${numero++}.'
                  : nivel.isEven
                  ? '•'
                  : '–',
              style: _estilo(const _Formato()),
            );
      final contenido = _parrafo(linea, const _Formato());
      resultado
        ..add(
          pdf.Padding(
            padding: pdf.EdgeInsets.only(left: sangria, bottom: 3),
            child: pdf.Row(
              crossAxisAlignment: pdf.CrossAxisAlignment.start,
              children: [
                pdf.SizedBox(width: ancho, child: marca),
                pdf.Expanded(
                  child: contenido.length == 1
                      ? contenido.single
                      : pdf.Column(
                          crossAxisAlignment: pdf.CrossAxisAlignment.start,
                          children: contenido,
                        ),
                ),
              ],
            ),
          ),
        )
        ..addAll(bloques(resto, sangria: sangria + ancho));
    }
    if (sangria == 0) resultado.add(pdf.SizedBox(height: 6));
    return resultado;
  }

  pdf.Widget _casilla(bool marcada, double lado) => pdf.CustomPaint(
    size: PdfPoint(lado, lado),
    painter: (lienzo, medida) {
      lienzo
        ..setStrokeColor(PdfColors.grey700)
        ..setLineWidth(.8)
        ..drawRect(.4, .4, medida.x - .8, medida.y - .8)
        ..strokePath();
      if (marcada) {
        lienzo
          ..setStrokeColor(acento)
          ..setLineWidth(1.3)
          ..moveTo(medida.x * .22, medida.y * .52)
          ..lineTo(medida.x * .42, medida.y * .28)
          ..lineTo(medida.x * .8, medida.y * .76)
          ..strokePath();
      }
    },
  );

  pdf.Widget _tabla(md.Element tabla) {
    final filas = <List<md.Element>>[];
    void recorrer(md.Node nodo) {
      if (nodo is! md.Element) return;
      if (nodo.tag == 'tr') {
        filas.add([...?nodo.children?.whereType<md.Element>()]);
      } else {
        (nodo.children ?? const <md.Node>[]).forEach(recorrer);
      }
    }

    recorrer(tabla);
    final columnas = filas.fold(
      0,
      (maximo, fila) => math.max(maximo, fila.length),
    );
    return pdf.Table(
      border: pdf.TableBorder.all(color: PdfColors.grey400, width: .5),
      defaultColumnWidth: const pdf.FlexColumnWidth(),
      children: [
        for (final fila in filas)
          pdf.TableRow(
            repeat: fila.every((celda) => celda.tag == 'th'),
            decoration: fila.every((celda) => celda.tag == 'th')
                ? const pdf.BoxDecoration(color: PdfColors.grey100)
                : null,
            children: [
              for (var columna = 0; columna < columnas; columna++)
                pdf.Padding(
                  padding: const pdf.EdgeInsets.all(5),
                  child: columna < fila.length
                      ? _parrafoTexto(
                          _enLinea(
                            fila[columna].children ?? const [],
                            _Formato(
                              tamano: 9,
                              negrita: fila[columna].tag == 'th',
                            ),
                          ),
                        )
                      : pdf.SizedBox(),
                ),
            ],
          ),
      ],
    );
  }

  List<pdf.InlineSpan> _enLinea(Iterable<md.Node> nodos, _Formato formato) => [
    for (final nodo in nodos) ..._nodoEnLinea(nodo, formato),
  ];

  Iterable<pdf.InlineSpan> _nodoEnLinea(md.Node nodo, _Formato formato) sync* {
    if (nodo is md.Text) {
      yield* _texto(nodo.text, formato);
      return;
    }
    if (nodo is! md.Element) return;
    final hijos = nodo.children ?? const <md.Node>[];
    switch (nodo.tag) {
      case 'strong':
        yield* _enLinea(hijos, formato.con(negrita: true));
      case 'em':
        yield* _enLinea(hijos, formato.con(cursiva: true));
      case 'del':
        yield* _enLinea(hijos, formato.con(tachado: true));
      case 'u':
        yield* _enLinea(hijos, formato.con(subrayado: true));
      case 'mark':
        final color = ColorResaltado.deClase(nodo.attributes['class']);
        yield* _enLinea(
          hijos,
          formato.con(
            resaltado: color == null
                ? PdfColors.yellow200
                : PdfColor.fromHex(color.claro),
          ),
        );
      case 'code':
        yield* _texto(nodo.textContent, formato.con(codigo: true));
      case 'br':
        yield pdf.TextSpan(text: '\n', style: _estilo(formato));
      case 'input':
        yield pdf.WidgetSpan(
          child: _casilla(
            nodo.attributes.containsKey('checked'),
            formato.tamano * .8,
          ),
        );
        yield pdf.TextSpan(text: ' ', style: _estilo(formato));
      case 'img':
        final adjunto = adjuntos[idImagen(nodo)];
        final alternativo = nodo.attributes['alt'] ?? '';
        yield* _texto(
          adjunto != null
              ? t('Adjunto: {nombre}', {'nombre': adjunto.nombre})
              : alternativo,
          formato.con(color: PdfColors.grey700),
        );
      case 'a':
        yield* _enlace(nodo, formato);
      // La llamada a una nota al pie: más pequeña y elevada.
      case 'sup':
        for (final tramo in _enLinea(
          hijos,
          formato.con(tamano: formato.tamano * .7),
        )) {
          yield tramo.copyWith(baseline: formato.tamano * .35);
        }
      default:
        yield* _enLinea(hijos, formato);
    }
  }

  Iterable<pdf.InlineSpan> _enlace(md.Element nodo, _Formato formato) sync* {
    final destino = nodo.attributes['href'] ?? '';
    final hijos = nodo.children ?? const <md.Node>[];
    // La flecha que vuelve a la llamada no sirve en papel.
    if (destino.startsWith('#fnref-')) return;
    if (destino.startsWith('adjunto:')) {
      // Un adjunto que no se imprime: su nombre basta para buscarlo.
      yield* _enLinea(hijos, formato);
      final adjunto = adjuntos[Adjunto.idDeEnlace(destino)];
      if (adjunto != null && nodo.textContent.trim() != adjunto.nombre) {
        yield* _texto(
          ' (${adjunto.nombre})',
          formato.con(color: PdfColors.grey700),
        );
      }
      return;
    }
    if (destino.startsWith('notekat:')) {
      final actual = _actual;
      final propia = actual == null
          ? null
          : plan?.ancla(destinoInterno(destino), actual);
      final ancla = actual == null
          ? anclaInterna(anclas, destino)
          : propia == null
          ? null
          : anclaDe(propia);
      yield* _enLinea(
        hijos,
        ancla == null
            ? formato
            : formato.con(color: acento, enlace: pdf.AnnotationLink(ancla)),
      );
      return;
    }
    final uri = Uri.tryParse(destino);
    yield* _enLinea(
      hijos,
      uri != null && const {'http', 'https', 'mailto'}.contains(uri.scheme)
          ? formato.con(
              color: acento,
              subrayado: true,
              enlace: pdf.AnnotationUrl(destino),
            )
          : formato,
    );
  }

  Iterable<pdf.InlineSpan> _texto(String texto, _Formato formato) sync* {
    if (texto.isEmpty) return;
    final estilo = _estilo(formato);
    if (formato.codigo || !(formato.negrita || formato.cursiva)) {
      yield pdf.TextSpan(
        text: texto,
        style: estilo,
        annotation: formato.enlace,
      );
      return;
    }
    for (final trozo in RegExp(r'\s+|\S+').allMatches(texto)) {
      final parte = trozo[0]!;
      if (parte.trim().isEmpty || !fuentes.admite(parte)) {
        yield pdf.TextSpan(
          text: parte,
          style: estilo,
          annotation: formato.enlace,
        );
        continue;
      }
      yield pdf.WidgetSpan(
        child: PalabraSintetica(
          parte,
          estilo,
          negrita: formato.negrita,
          cursiva: formato.cursiva,
        ),
        baseline: fuentes.descenso * estilo.fontSize!,
        style: estilo,
        annotation: formato.enlace,
      );
    }
  }
}

/// Título en minúsculas → identificador de la primera nota con ese título,
/// como resuelve la aplicación los enlaces `[[Título]]`.
Map<String, String> indiceTitulos(
  Iterable<({String id, String titulo})> notas,
) {
  final indice = <String, String>{};
  for (final nota in notas) {
    indice.putIfAbsent(nota.titulo.trim().toLowerCase(), () => nota.id);
  }
  return indice;
}

String _decodificar(String destino) {
  try {
    return Uri.decodeComponent(destino).trim();
  } catch (_) {
    return destino.trim();
  }
}

/// El destino de un enlace `notekat:` tal como lo escribió la nota.
String destinoInterno(String enlace) => _decodificar(enlace.substring(8));

/// El ancla de la nota a la que lleva un enlace `notekat:`, también con
/// sección (`[[Nota#Sección]]` lleva al principio de la nota). Nula si esa
/// nota no está en el archivo.
String? anclaInterna(Map<String, String> anclas, String enlace) {
  for (final lectura in DestinoEnlace.lecturas(destinoInterno(enlace))) {
    if (lectura.nota.isEmpty) continue;
    if (anclas[lectura.nota.toLowerCase()] case final ancla?) return ancla;
  }
  return null;
}
