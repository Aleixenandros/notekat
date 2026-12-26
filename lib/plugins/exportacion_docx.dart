import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:pdf/pdf.dart' show PdfImageOrientation, PdfPageFormat;
import 'package:pdf/widgets.dart' show MemoryImage;

import '../dominio/adjunto.dart';
import '../dominio/color_resaltado.dart';
import '../dominio/coloreado_codigo.dart';
import '../dominio/formatos_markdown.dart';
import '../idiomas/gestor_idiomas.dart';
import 'diagrama_exportado.dart';
import 'ajustes_exportacion.dart';
import 'exportacion_pdf.dart';
import 'incrustaciones_exportacion.dart';

/// El formato en línea que se va acumulando al recorrer el Markdown.
class _Formato {
  const _Formato({
    this.negrita = false,
    this.cursiva = false,
    this.codigo = false,
    this.tachado = false,
    this.subrayado = false,
    this.resaltado,
    this.elevado = false,
    this.enlace = false,
    this.color,
  });

  final bool negrita;
  final bool cursiva;
  final bool codigo;
  final bool tachado;
  final bool subrayado;

  /// RRGGBB del fondo; vacío, el amarillo de Word.
  final String? resaltado;
  final bool elevado;
  final bool enlace;

  /// RRGGBB; sin él, el del estilo del párrafo.
  final String? color;

  _Formato con({
    bool? negrita,
    bool? cursiva,
    bool? codigo,
    bool? tachado,
    bool? subrayado,
    String? resaltado,
    bool? elevado,
    bool? enlace,
    String? color,
  }) => _Formato(
    negrita: negrita ?? this.negrita,
    cursiva: cursiva ?? this.cursiva,
    codigo: codigo ?? this.codigo,
    tachado: tachado ?? this.tachado,
    subrayado: subrayado ?? this.subrayado,
    resaltado: resaltado ?? this.resaltado,
    elevado: elevado ?? this.elevado,
    enlace: enlace ?? this.enlace,
    color: color ?? this.color,
  );

  /// Las propiedades del tramo, en el orden que pide el formato.
  String get xml {
    final partes = [
      if (enlace) '<w:rStyle w:val="Hyperlink"/>',
      if (codigo) '<w:rFonts $_fuenteMono/>',
      if (negrita) '<w:b/><w:bCs/>',
      if (cursiva) '<w:i/><w:iCs/>',
      if (tachado) '<w:strike/>',
      if (color != null) '<w:color w:val="$color"/>',
      if (codigo) '<w:sz w:val="20"/><w:szCs w:val="20"/>',
      if (resaltado == '') '<w:highlight w:val="yellow"/>',
      if (subrayado) '<w:u w:val="single"/>',
      if (resaltado?.isNotEmpty ?? false)
        '<w:shd w:val="clear" w:color="auto" w:fill="$resaltado"/>'
      else if (codigo && resaltado == null)
        '<w:shd w:val="clear" w:color="auto" w:fill="EEECF2"/>',
      if (elevado) '<w:vertAlign w:val="superscript"/>',
    ];
    return partes.isEmpty ? '' : '<w:rPr>${partes.join()}</w:rPr>';
  }

  static const _fuenteMono =
      'w:ascii="Consolas" w:hAnsi="Consolas" w:cs="Consolas"';
}

/// Dónde cae un bloque: dentro de una lista, de una cita o de una celda.
/// Las medidas van en veinteavos de punto, como en el documento.
class _Sitio {
  const _Sitio({
    required this.ancho,
    this.sangria = 0,
    this.nivel = 0,
    this.linea,
    this.raya = 0,
    this.estilo,
  });

  /// Lo que mide de ancho la página, o la celda, sin descontar [sangria].
  final int ancho;
  final int sangria;

  /// Cuántas listas lo contienen.
  final int nivel;

  /// Color de la raya de la izquierda, en las citas y las notas incrustadas.
  final String? linea;

  /// La sangría en la que está esa raya, que no se mueve con las listas.
  final int raya;

  /// El estilo de sus párrafos; nulo, el normal.
  final String? estilo;

  int get libre => math.max(400, ancho - sangria);

  _Sitio con({int mas = 0, int? nivel, String? linea, String? estilo}) =>
      _Sitio(
        ancho: ancho,
        sangria: sangria + mas,
        nivel: nivel ?? this.nivel,
        linea: linea ?? this.linea,
        raya: linea == null ? raya : sangria + mas,
        estilo: estilo ?? this.estilo,
      );
}

/// Un XML del documento con las relaciones a sus enlaces e imágenes.
class _Parte {
  final _ids = <(String, String, bool), String>{};

  String relacion(String tipo, String destino, {bool externo = false}) =>
      _ids.putIfAbsent((tipo, destino, externo), () => 'r${_ids.length + 1}');

  bool get vacia => _ids.isEmpty;

  String get xml => [
    '$_cabeceraXml<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">',
    for (final MapEntry(key: (tipo, destino, externo), value: id)
        in _ids.entries)
      '<Relationship Id="$id" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/$tipo" Target="${_x(destino)}"${externo ? ' TargetMode="External"' : ''}/>',
    '</Relationships>',
  ].join();
}

const _cabeceraXml =
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n';

const _espacios =
    'xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" '
    'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" '
    'xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing" '
    'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
    'xmlns:pic="http://schemas.openxmlformats.org/drawingml/2006/picture" '
    'xmlns:mc="http://schemas.openxmlformats.org/markup-compatibility/2006" '
    'xmlns:w14="http://schemas.microsoft.com/office/word/2010/wordml" '
    'xmlns:v="urn:schemas-microsoft-com:vml" '
    'xmlns:o="urn:schemas-microsoft-com:office:office" '
    'mc:Ignorable="w14"';

/// Lo que XML no admite ni escapado, que haría ilegible el documento entero:
/// caracteres de control y mitades sueltas de un carácter doble.
final _noXml = RegExp(
  r'[\x00-\x08\x0B\x0C\x0E-\x1F\uFFFE\uFFFF]'
  r'|[\uD800-\uDBFF](?![\uDC00-\uDFFF])'
  r'|(?<![\uD800-\uDBFF])[\uDC00-\uDFFF]',
);

String _x(String texto) => texto
    .replaceAll(_noXml, '')
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

/// Una nota del documento: su título, si se pone, y sus bloques.
typedef NotaDocx = ({
  String id,
  String? titulo,
  String? datos,
  List<md.Node> nodos,
  ContenidoExportado? contenido,
});

/// Convierte el Markdown de las notas en un documento de Word con estilos,
/// listas, tablas, casillas y notas al pie propios de Word, para seguir
/// escribiendo en él y no solo leerlo.
class MaquetaDocx {
  MaquetaDocx({
    required this.ajustes,
    required this.adjuntos,
    required this.anclas,
    this.plan,
  });

  final AjustesExportacion ajustes;

  /// Los adjuntos de las notas, por identificador.
  final Map<String, Adjunto> adjuntos;

  /// Título en minúsculas → identificador de cada nota del documento.
  final Map<String, String> anclas;

  /// Con él, el documento lleva dentro el contenido de sus notas
  /// incrustadas; sin él, cada una queda como un enlace.
  final PlanIncrustaciones? plan;

  /// Adjuntos que han quedado dentro del documento como imagen.
  final incrustados = <String>{};

  static const _acento = '7051B8';
  static const _tenue = '6B6573';
  static const _gris = 'BDBDBD';
  static const _margen = 1134; // 2 cm
  static const _sangria = 360;
  static const _imagenes = {
    'image/png': 'png',
    'image/jpeg': 'jpg',
    'image/gif': 'gif',
  };

  /// Los mismos colores que la lectura con el tema claro.
  static const _coloresCodigo = {
    TipoFicha.palabraClave: 'CF222E',
    TipoFicha.literal: '0550AE',
    TipoFicha.cadena: '0A3069',
    TipoFicha.numero: '0550AE',
    TipoFicha.comentario: '6E7781',
    TipoFicha.funcion: '8250DF',
    TipoFicha.tipo: '953800',
    TipoFicha.propiedad: '0550AE',
    TipoFicha.etiqueta: '116329',
  };

  final _documento = _Parte();
  final _pies = _Parte();
  late _Parte _parte = _documento;

  /// Lo que contienen las notas al pie, en su orden.
  final _notasPie = <String>[];

  /// Las definiciones del contenido que se está maquetando y el número de
  /// las que ya se han llamado.
  var _definiciones = <String, md.Element>{};
  var _numeros = <String, int>{};

  /// La nota, o la incrustada, que se está maquetando.
  ContenidoExportado? _actual;

  final _marcadores = <String, String>{};
  final _listas = <({int nivel, int inicio})>[];
  final _medios = <String, Adjunto>{};
  final _medidas = <String, MemoryImage?>{};
  var _dibujos = 0;
  var _inicioMarcador = 0;
  var _saltarPagina = false;

  /// Las imágenes que Word enseña sin convertir.
  static bool esIncrustable(Adjunto adjunto) =>
      _imagenes.containsKey(adjunto.tipoMime);

  /// Adjuntos que irán dentro del documento como imagen, sin maquetarlo. A
  /// diferencia del PDF, también los de las tablas y los títulos.
  static Set<String> imagenesIncrustables(Iterable<md.Node> nodos) => {
    for (final nodo in nodos)
      if (MaquetaPdf.idImagen(nodo) case final id?)
        id
      else if (nodo is md.Element)
        ...imagenesIncrustables(nodo.children ?? const []),
  };

  late final ({int ancho, int alto}) _pagina = () {
    final papel = switch (ajustes.papel) {
      PapelExportacion.a4 => PdfPageFormat.a4,
      PapelExportacion.a5 => PdfPageFormat.a5,
      PapelExportacion.carta => PdfPageFormat.letter,
    };
    final (ancho, alto) = (
      (papel.width * 20).round(),
      (papel.height * 20).round(),
    );
    return ajustes.horizontal
        ? (ancho: alto, alto: ancho)
        : (ancho: ancho, alto: alto);
  }();

  int get _anchoUtil => _pagina.ancho - 2 * _margen;
  int get _altoUtil => _pagina.alto - 2 * _margen;

  /// El archivo `.docx` con [notas], cada una en su página.
  Uint8List componer(
    List<NotaDocx> notas, {
    required String titulo,
    required DateTime fecha,
  }) {
    final cuerpo = StringBuffer();
    for (final (indice, nota) in notas.indexed) {
      _saltarPagina = indice > 0;
      cuerpo.write(_encabezadoNota(nota));
      cuerpo.write(
        _contenido(nota.nodos, nota.contenido, _Sitio(ancho: _anchoUtil)),
      );
    }

    final piezas = <String, List<int>>{};
    void anadir(String ruta, String xml) => piezas[ruta] = utf8.encode(xml);
    final tipos = <String, String>{
      'document': 'document.main',
      'styles': 'styles',
      'settings': 'settings',
      'numbering': 'numbering',
      'footnotes': 'footnotes',
    };
    for (final tipo in tipos.keys.skip(1)) {
      _documento.relacion(tipo, '$tipo.xml');
    }
    var referencias = '';
    if (_marcaAgua() case (final String xml, final _Parte parte)) {
      tipos['header1'] = 'header';
      anadir('word/header1.xml', xml);
      if (!parte.vacia) anadir('word/_rels/header1.xml.rels', parte.xml);
      if (ajustes.imagen case final imagen?) {
        piezas['word/media/marca.png'] = imagen;
      }
      referencias +=
          '<w:headerReference w:type="default" r:id="${_documento.relacion('header', 'header1.xml')}"/>';
    }
    if (ajustes.paginas) {
      tipos['footer1'] = 'footer';
      anadir(
        'word/footer1.xml',
        '$_cabeceraXml<w:ftr $_espacios><w:p><w:pPr><w:pStyle w:val="Footer"/></w:pPr>'
            '<w:r><w:t xml:space="preserve">Notekat · </w:t></w:r>'
            '<w:fldSimple w:instr=" PAGE "><w:r><w:t>1</w:t></w:r></w:fldSimple></w:p></w:ftr>',
      );
      referencias +=
          '<w:footerReference w:type="default" r:id="${_documento.relacion('footer', 'footer1.xml')}"/>';
    }
    anadir(
      'word/document.xml',
      '$_cabeceraXml<w:document $_espacios><w:body>$cuerpo'
          '<w:sectPr>$referencias<w:pgSz w:w="${_pagina.ancho}" w:h="${_pagina.alto}"${ajustes.horizontal ? ' w:orient="landscape"' : ''}/>'
          '<w:pgMar w:top="$_margen" w:right="$_margen" w:bottom="$_margen" w:left="$_margen" w:header="567" w:footer="567" w:gutter="0"/>'
          '</w:sectPr></w:body></w:document>',
    );
    anadir('word/_rels/document.xml.rels', _documento.xml);
    anadir('word/styles.xml', _estilos());
    anadir('word/settings.xml', _configuracion);
    anadir('word/numbering.xml', _numeracion());
    anadir(
      'word/footnotes.xml',
      '$_cabeceraXml<w:footnotes $_espacios>'
          '<w:footnote w:type="separator" w:id="-1"><w:p><w:r><w:separator/></w:r></w:p></w:footnote>'
          '<w:footnote w:type="continuationSeparator" w:id="0"><w:p><w:r><w:continuationSeparator/></w:r></w:p></w:footnote>'
          '${[for (final (indice, nota) in _notasPie.indexed) '<w:footnote w:id="${indice + 1}">$nota</w:footnote>'].join()}'
          '</w:footnotes>',
    );
    if (!_pies.vacia) anadir('word/_rels/footnotes.xml.rels', _pies.xml);
    for (final MapEntry(key: ruta, value: adjunto) in _medios.entries) {
      piezas['word/$ruta'] = adjunto.bytes;
    }
    final momento = '${fecha.toUtc().toIso8601String().split('.').first}Z';
    anadir(
      'docProps/core.xml',
      '$_cabeceraXml<cp:coreProperties xmlns:cp="http://schemas.openxmlformats.org/package/2006/metadata/core-properties" xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:dcterms="http://purl.org/dc/terms/" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">'
          '<dc:title>${_x(titulo)}</dc:title><dc:creator>Notekat</dc:creator>'
          '<dcterms:created xsi:type="dcterms:W3CDTF">$momento</dcterms:created>'
          '<dcterms:modified xsi:type="dcterms:W3CDTF">$momento</dcterms:modified></cp:coreProperties>',
    );

    final paquete = Archive()
      // Word espera encontrar los tipos al principio.
      ..addFile(
        ArchiveFile.string(
          '[Content_Types].xml',
          '$_cabeceraXml<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
              '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
              '<Default Extension="xml" ContentType="application/xml"/>'
              '${[for (final MapEntry(:key, :value) in _imagenes.entries) '<Default Extension="$value" ContentType="$key"/>'].join()}'
              '${[for (final MapEntry(:key, :value) in tipos.entries) '<Override PartName="/word/$key.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.$value+xml"/>'].join()}'
              '<Override PartName="/docProps/core.xml" ContentType="application/vnd.openxmlformats-package.core-properties+xml"/>'
              '</Types>',
        ),
      )
      ..addFile(
        ArchiveFile.string(
          '_rels/.rels',
          '$_cabeceraXml<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
              '<Relationship Id="r1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>'
              '<Relationship Id="r2" Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties" Target="docProps/core.xml"/>'
              '</Relationships>',
        ),
      );
    for (final MapEntry(:key, :value) in piezas.entries) {
      paquete.addFile(ArchiveFile(key, value.length, value));
    }
    return Uint8List.fromList(ZipEncoder().encode(paquete));
  }

  /// El título de la nota, con el marcador al que llevan sus enlaces
  /// internos. Sin título queda solo el marcador.
  String _encabezadoNota(NotaDocx nota) {
    final sitio = _Sitio(ancho: _anchoUtil);
    return [
      if (nota.titulo case final titulo?)
        _parrafo(
          _marcar(nota.id, _tramo(titulo, const _Formato())),
          sitio,
          estilo: 'Title',
        )
      else
        _parrafo(_marcar(nota.id, ''), sitio, estilo: 'Marcador'),
      if (nota.datos case final datos?)
        _parrafo(_tramo(datos, const _Formato()), sitio, estilo: 'Datos'),
    ].join();
  }

  /// Los bloques de una nota o de una incrustada: sus enlaces y sus notas al
  /// pie se resuelven desde ella.
  String _contenido(
    List<md.Node> nodos,
    ContenidoExportado? contenido,
    _Sitio sitio,
  ) {
    final antes = (_actual, _definiciones, _numeros);
    _actual = contenido;
    _definiciones = {
      for (final seccion in nodos.whereType<md.Element>())
        if (seccion.tag == 'section')
          for (final lista
              in (seccion.children ?? const <md.Node>[])
                  .whereType<md.Element>())
            for (final nota
                in (lista.children ?? const <md.Node>[])
                    .whereType<md.Element>())
              if (nota.attributes['id'] case final id?) '#$id': nota,
    };
    _numeros = {};
    try {
      return _bloques(nodos, sitio);
    } finally {
      _actual = antes.$1;
      _definiciones = antes.$2;
      _numeros = antes.$3;
    }
  }

  String _bloques(List<md.Node> nodos, _Sitio sitio) =>
      nodos.map((nodo) => _bloque(nodo, sitio)).join();

  String _bloque(md.Node nodo, _Sitio sitio) {
    if (nodo is! md.Element) return _parrafoDe([nodo], sitio);
    final hijos = nodo.children ?? const <md.Node>[];
    if (RegExp(r'^h[1-6]$').hasMatch(nodo.tag)) {
      final texto = _enLinea(hijos, const _Formato(), sitio);
      final ancla = _actual?.anclaTitulo(nodo);
      return _parrafo(
        ancla == null ? texto : _marcar(ancla, texto),
        sitio,
        estilo: 'Heading${nodo.tag.substring(1)}',
      );
    }
    switch (nodo.tag) {
      case NotaIncrustada.etiqueta when _actual != null:
        return _incrustada(nodo, sitio);
      case 'ul' || 'ol':
        return _lista(nodo, sitio);
      case 'pre':
        if (_diagramas[nodo.textContent] case final diagrama?
            when esDiagrama(nodo)) {
          return _parrafo(_diagrama(diagrama, sitio), sitio);
        }
        return _parrafo(_codigo(nodo), sitio, estilo: 'Codigo');
      case 'blockquote':
        return _bloques(
          hijos,
          sitio.con(mas: 240, linea: _gris, estilo: 'Quote'),
        );
      case 'table':
        return _tabla(nodo, sitio);
      // Las notas al pie van donde se llaman, como las de Word.
      case 'section':
        return '';
      case 'hr':
        return _parrafo('', sitio, estilo: 'Separador');
      default:
        return _parrafoDe(hijos, sitio);
    }
  }

  String _parrafoDe(List<md.Node> nodos, _Sitio sitio) {
    final vacio = nodos.every(
      (nodo) =>
          (nodo is md.Text && nodo.text.trim().isEmpty) ||
          (nodo is md.Element && nodo.tag == 'br'),
    );
    return vacio
        ? ''
        : _parrafo(_enLinea(nodos, const _Formato(), sitio), sitio);
  }

  /// Un párrafo. Sus propiedades van en el orden que pide el formato.
  String _parrafo(
    String contenido,
    _Sitio sitio, {
    String? estilo,
    int? lista,
    bool colgar = false,
    String? alineacion,
  }) {
    final salto = _saltarPagina;
    _saltarPagina = false;
    final nombre = estilo ?? sitio.estilo;
    final propiedades = [
      if (nombre != null) '<w:pStyle w:val="$nombre"/>',
      if (salto) '<w:pageBreakBefore/>',
      if (lista != null)
        '<w:numPr><w:ilvl w:val="${math.min(sitio.nivel - 1, 8)}"/><w:numId w:val="$lista"/></w:numPr>',
      if (sitio.linea case final color?)
        // Se dibuja junto al texto: hay que apartarla lo que avanza la lista,
        // hasta los 31 puntos que admite Word.
        '<w:pBdr><w:left w:val="single" w:sz="12" w:space="${math.min(31, 8 + (sitio.sangria - (colgar || lista != null ? _sangria : 0) - sitio.raya) ~/ 20)}" w:color="$color"/></w:pBdr>',
      if (colgar)
        '<w:tabs><w:tab w:val="left" w:pos="${sitio.sangria}"/></w:tabs>',
      if (sitio.sangria > 0)
        '<w:ind w:left="${sitio.sangria}"${colgar || lista != null ? ' w:hanging="$_sangria"' : ''}/>',
      if (alineacion != null) '<w:jc w:val="$alineacion"/>',
    ];
    return '<w:p>${propiedades.isEmpty ? '' : '<w:pPr>${propiedades.join()}</w:pPr>'}$contenido</w:p>';
  }

  /// El nombre del marcador de [ancla]: Word solo admite letras, cifras y
  /// guiones bajos, y no más de cuarenta.
  String _marcador(String ancla) =>
      _marcadores.putIfAbsent(ancla, () => 'nota_${_marcadores.length + 1}');

  String _marcar(String ancla, String contenido) {
    final id = ++_inicioMarcador;
    return '<w:bookmarkStart w:id="$id" w:name="${_marcador(ancla)}"/>$contenido<w:bookmarkEnd w:id="$id"/>';
  }

  /// `![[Nota]]` con el contenido incluido: su título y sus bloques tras una
  /// raya del color de los enlaces. La que no entra queda como su enlace y
  /// el porqué; la que ya está más arriba, como un enlace que vuelve a ella.
  String _incrustada(md.Element nodo, _Sitio sitio) {
    final incrustacion = plan?.de(nodo);
    final dentro = incrustacion?.contenido;
    const tenue = _Formato(color: _tenue);
    if (incrustacion == null || dentro == null) {
      final vuelta = incrustacion?.ancla;
      final aviso = incrustacion?.aviso;
      return _parrafo(
        [
          if (vuelta == null)
            _enLinea(nodo.children ?? const [], const _Formato(), sitio)
          else
            _enlaceInterno(
              vuelta,
              _tramo(nodo.textContent, const _Formato(enlace: true)),
            ),
          if (aviso != null) _tramo(' · $aviso', tenue),
        ].join(),
        sitio,
      );
    }
    final interior = sitio.con(mas: 240, linea: _acento);
    return [
      _parrafo(
        _marcar(dentro.ancla, _tramo(incrustacion.titulo, const _Formato())),
        interior,
        estilo: 'Incrustada',
      ),
      if (dentro.vacio)
        _parrafo(_tramo(t('La nota está vacía.'), tenue), interior)
      else
        _contenido(dentro.nodos, dentro, interior),
    ].join();
  }

  String _lista(md.Element lista, _Sitio sitio) {
    final int numero;
    if (lista.tag == 'ol') {
      // Cada lista numerada lleva la suya; si no, seguiría la cuenta de la
      // anterior.
      _listas.add((
        nivel: math.min(sitio.nivel, 8),
        inicio: int.tryParse(lista.attributes['start'] ?? '') ?? 1,
      ));
      numero = _listas.length + 1;
    } else {
      numero = 1;
    }
    final dentro = sitio.con(mas: _sangria, nivel: sitio.nivel + 1);
    final resultado = StringBuffer();
    for (final elemento
        in (lista.children ?? const <md.Node>[]).whereType<md.Element>()) {
      final (linea, resto) = MaquetaPdf.partirElemento(
        elemento,
        incrustadas: _actual != null,
      );
      bool? marcada;
      if (linea.firstOrNull case final md.Element primero
          when primero.tag == 'input') {
        marcada = primero.attributes.containsKey('checked');
        linea.removeAt(0);
        if (linea.firstOrNull case final md.Text texto) {
          linea[0] = md.Text(texto.text.trimLeft());
        }
      }
      final texto = _enLinea(linea, const _Formato(), dentro);
      resultado
        ..write(
          _parrafo(
            marcada == null
                ? texto
                : '${_casilla(marcada)}<w:r><w:tab/></w:r>$texto',
            dentro,
            estilo: sitio.estilo ?? 'ListParagraph',
            lista: marcada == null ? numero : null,
            colgar: marcada != null,
          ),
        )
        ..write(_bloques(resto, dentro));
    }
    return resultado.toString();
  }

  /// Una casilla de Word, que se marca con un clic.
  String _casilla(bool marcada) =>
      '<w:sdt><w:sdtPr><w14:checkbox><w14:checked w14:val="${marcada ? 1 : 0}"/>'
      '<w14:checkedState w14:val="2612" w14:font="Segoe UI Symbol"/><w14:uncheckedState w14:val="2610" w14:font="Segoe UI Symbol"/>'
      '</w14:checkbox></w:sdtPr><w:sdtContent><w:r><w:rPr><w:rFonts w:ascii="Segoe UI Symbol" w:hAnsi="Segoe UI Symbol" w:cs="Segoe UI Symbol"/></w:rPr>'
      '<w:t>${marcada ? '☒' : '☐'}</w:t></w:r></w:sdtContent></w:sdt>';

  String _codigo(md.Element nodo) {
    final codigo = nodo.textContent.replaceFirst(RegExp(r'\n$'), '');
    final clase = (nodo.children ?? const <md.Node>[])
        .whereType<md.Element>()
        .firstOrNull
        ?.attributes['class'];
    final lenguaje = ColoreadoCodigo.lenguaje(clase);
    if (!ColoreadoCodigo.conoce(lenguaje)) {
      return _tramo(codigo, const _Formato());
    }
    return [
      for (final ficha in ColoreadoCodigo.fichas(codigo, lenguaje))
        _tramo(
          ficha.texto,
          _Formato(
            color: _coloresCodigo[ficha.tipo],
            cursiva: ficha.tipo == TipoFicha.comentario,
          ),
        ),
    ].join();
  }

  String _tabla(md.Element tabla, _Sitio sitio) {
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
    final columnas = filas.fold(0, (m, fila) => math.max(m, fila.length));
    if (columnas == 0) return '';
    // Cada columna, según lo que lleva: Word las reajusta, pero no todos los
    // programas que abren el documento lo hacen.
    final pesos = [
      for (var i = 0; i < columnas; i++)
        filas.fold(
          6,
          (m, fila) => i < fila.length
              ? math.max(m, math.min(40, fila[i].textContent.length))
              : m,
        ),
    ];
    final total = pesos.fold(0, (suma, peso) => suma + peso);
    final anchos = [for (final peso in pesos) sitio.libre * peso ~/ total];
    String celda(List<md.Element> fila, int columna) {
      final dentro = _Sitio(ancho: anchos[columna] - 216, estilo: 'Celda');
      final nodo = columna < fila.length ? fila[columna] : null;
      final contenido = nodo == null
          ? ''
          : _enLinea(
              nodo.children ?? const [],
              _Formato(negrita: nodo.tag == 'th'),
              dentro,
            );
      final alineacion = switch (nodo?.attributes['align']) {
        'center' => 'center',
        'right' => 'right',
        _ => null,
      };
      return '<w:tc><w:tcPr><w:tcW w:w="${anchos[columna]}" w:type="dxa"/>'
          '${nodo?.tag == 'th' ? '<w:shd w:val="clear" w:color="auto" w:fill="F5F2FA"/>' : ''}</w:tcPr>'
          '${_parrafo(contenido, dentro, alineacion: alineacion)}</w:tc>';
    }

    String borde(String lado) =>
        '<w:$lado w:val="single" w:sz="4" w:space="0" w:color="$_gris"/>';
    return '<w:tbl><w:tblPr><w:tblW w:w="${anchos.fold(0, (a, b) => a + b)}" w:type="dxa"/>'
        '${sitio.sangria > 0 ? '<w:tblInd w:w="${sitio.sangria}" w:type="dxa"/>' : ''}'
        '<w:tblBorders>${['top', 'left', 'bottom', 'right', 'insideH', 'insideV'].map(borde).join()}</w:tblBorders>'
        '<w:tblCellMar><w:left w:w="108" w:type="dxa"/><w:right w:w="108" w:type="dxa"/></w:tblCellMar></w:tblPr>'
        '<w:tblGrid>${anchos.map((ancho) => '<w:gridCol w:w="$ancho"/>').join()}</w:tblGrid>'
        '${[
          for (final fila in filas) '<w:tr><w:trPr><w:cantSplit/>${fila.every((c) => c.tag == 'th') ? '<w:tblHeader/>' : ''}</w:trPr>${[for (var i = 0; i < columnas; i++) celda(fila, i)].join()}</w:tr>',
        ].join()}'
        // Dos tablas seguidas se unirían, y un documento no puede acabar en
        // una.
        '</w:tbl>${_parrafo('', _Sitio(ancho: sitio.ancho), estilo: 'TrasTabla')}';
  }

  String _enLinea(Iterable<md.Node> nodos, _Formato formato, _Sitio sitio) =>
      nodos.map((nodo) => _nodoEnLinea(nodo, formato, sitio)).join();

  String _nodoEnLinea(md.Node nodo, _Formato formato, _Sitio sitio) {
    if (nodo is md.Text) return _tramo(nodo.text, formato);
    if (nodo is! md.Element) return '';
    final hijos = nodo.children ?? const <md.Node>[];
    String con(_Formato formato) => _enLinea(hijos, formato, sitio);
    return switch (nodo.tag) {
      'strong' => con(formato.con(negrita: true)),
      'em' => con(formato.con(cursiva: true)),
      'del' => con(formato.con(tachado: true)),
      'u' => con(formato.con(subrayado: true)),
      'mark' => con(
        formato.con(
          resaltado:
              ColorResaltado.deClase(nodo.attributes['class'])?.claro ?? '',
        ),
      ),
      'sup' => con(formato.con(elevado: true)),
      'code' => _tramo(nodo.textContent, formato.con(codigo: true)),
      'br' => '<w:r><w:br/></w:r>',
      'input' =>
        '${_casilla(nodo.attributes.containsKey('checked'))}'
            '${_tramo(' ', formato)}',
      'img' => _imagen(nodo, formato, sitio),
      'a' => _enlace(nodo, formato, sitio),
      _ => con(formato),
    };
  }

  /// Texto con un mismo formato: sus saltos y sus tabuladores tienen
  /// elemento propio.
  String _tramo(String texto, _Formato formato) {
    if (texto.isEmpty) return '';
    final contenido = StringBuffer();
    for (final trozo in RegExp(r'\r?\n|\t|[^\r\n\t]+').allMatches(texto)) {
      contenido.write(switch (trozo[0]!) {
        '\t' => '<w:tab/>',
        '\n' || '\r\n' => '<w:br/>',
        final letras => '<w:t xml:space="preserve">${_x(letras)}</w:t>',
      });
    }
    return '<w:r>${formato.xml}$contenido</w:r>';
  }

  String _enlaceInterno(String ancla, String contenido) =>
      '<w:hyperlink w:anchor="${_marcador(ancla)}" w:history="1">$contenido</w:hyperlink>';

  String _enlaceExterno(String destino, String contenido) =>
      '<w:hyperlink r:id="${_parte.relacion('hyperlink', destino, externo: true)}" w:history="1">$contenido</w:hyperlink>';

  String _enlace(md.Element nodo, _Formato formato, _Sitio sitio) {
    final destino = nodo.attributes['href'] ?? '';
    final hijos = nodo.children ?? const <md.Node>[];
    // Word ya sabe volver de una nota al pie a su llamada.
    if (destino.startsWith('#fnref-')) return '';
    if (destino.startsWith('#fn-')) {
      return _notaAlPie(destino, nodo.textContent);
    }
    String contenido({bool enlace = false}) =>
        _enLinea(hijos, enlace ? formato.con(enlace: true) : formato, sitio);
    if (destino.startsWith('adjunto:')) {
      final adjunto = adjuntos[Adjunto.idDeEnlace(destino)];
      if (adjunto == null) return contenido();
      return '${_aAdjunto(adjunto, contenido(enlace: true))}'
          '${nodo.textContent.trim() == adjunto.nombre ? '' : _tramo(' (${adjunto.nombre})', formato.con(color: _tenue))}';
    }
    if (destino.startsWith('notekat:')) {
      final actual = _actual;
      final ancla = actual == null
          ? anclaInterna(anclas, destino)
          : plan?.ancla(destinoInterno(destino), actual);
      return ancla == null
          ? contenido()
          : _enlaceInterno(ancla, contenido(enlace: true));
    }
    // Word da por dañado el documento entero si la dirección no es válida.
    final uri = Uri.tryParse(destino);
    final valida =
        uri != null &&
        (uri.scheme == 'mailto'
            ? uri.path.isNotEmpty
            : const {'http', 'https'}.contains(uri.scheme) &&
                  uri.host.isNotEmpty);
    return valida
        ? _enlaceExterno(uri.toString(), contenido(enlace: true))
        : contenido();
  }

  /// El enlace al archivo que viaja en el ZIP, al lado del documento.
  String _aAdjunto(Adjunto adjunto, String contenido) =>
      _enlaceExterno(adjunto.enlaceExportado, contenido);

  /// La llamada a una nota al pie, que Word numera y coloca en su página.
  String _notaAlPie(String destino, String numero) {
    final definicion = _definiciones[destino];
    // Dentro de una nota al pie no caben otras: se lee entre paréntesis.
    if (definicion == null || identical(_parte, _pies)) {
      final texto = definicion?.textContent.replaceAll('↩', '').trim();
      return _tramo(
        texto == null || texto.isEmpty ? '[$numero]' : ' ($texto)',
        const _Formato(),
      );
    }
    final ancla =
        '${_actual?.ancla ?? identityHashCode(_definiciones)}$destino';
    if (_numeros[destino] case final repetida?) {
      // La segunda llamada a la misma nota repite su número y lleva a ella.
      return '<w:fldSimple w:instr=" NOTEREF ${_marcador(ancla)} \\f \\h "><w:r><w:rPr><w:rStyle w:val="FootnoteReference"/></w:rPr>'
          '<w:t>$repetida</w:t></w:r></w:fldSimple>';
    }
    // Se guarda el sitio antes de maquetarla para que el número sea el suyo.
    final indice = _notasPie.length;
    _notasPie.add('');
    _numeros[destino] = indice + 1;
    _parte = _pies;
    const llamada =
        '<w:r><w:rPr><w:rStyle w:val="FootnoteReference"/></w:rPr><w:footnoteRef/></w:r>';
    final sitio = _Sitio(ancho: _anchoUtil, estilo: 'FootnoteText');
    final (linea, resto) = MaquetaPdf.partirElemento(definicion);
    _notasPie[indice] =
        '${_parrafo('$llamada${_tramo(' ', const _Formato())}${_enLinea(linea, const _Formato(), sitio)}', sitio)}'
        '${_bloques(resto, sitio)}';
    _parte = _documento;
    return _marcar(
      ancla,
      '<w:r><w:rPr><w:rStyle w:val="FootnoteReference"/></w:rPr><w:footnoteReference w:id="${indice + 1}"/></w:r>',
    );
  }

  String _imagen(md.Element nodo, _Formato formato, _Sitio sitio) {
    final adjunto = adjuntos[MaquetaPdf.idImagen(nodo)];
    final alternativo = nodo.attributes['alt'] ?? '';
    final tenue = formato.con(color: _tenue);
    if (adjunto == null) return _tramo(alternativo, tenue);
    final imagen = _medidas.putIfAbsent(adjunto.id, () {
      if (!esIncrustable(adjunto)) return null;
      try {
        return MemoryImage(adjunto.bytes);
      } catch (_) {
        // Dañada o sin cabecera reconocible: aparece por su nombre.
        return null;
      }
    });
    final ancho = imagen?.width ?? 0;
    final alto = imagen?.height ?? 0;
    if (imagen == null || ancho <= 0 || alto <= 0) {
      return _aAdjunto(
        adjunto,
        _tramo(
          t('Adjunto: {nombre}', {'nombre': adjunto.nombre}),
          formato.con(enlace: true),
        ),
      );
    }
    incrustados.add(adjunto.id);
    final ruta = 'media/${adjunto.id}.${_imagenes[adjunto.tipoMime]}';
    _medios[ruta] = adjunto;
    // A su tamaño a 96 ppp (15 veinteavos de punto por píxel), sin pasar del
    // ancho libre ni del 70 % del alto de la página.
    final escala = [
      1.0,
      sitio.libre / (ancho * 15),
      _altoUtil * .7 / (alto * 15),
    ].reduce(math.min);
    return _dibujo(
      relacion: _parte.relacion('image', ruta),
      nombre: adjunto.nombre,
      descripcion: alternativo,
      ancho: (ancho * 9525 * escala).round(),
      alto: (alto * 9525 * escala).round(),
      orientacion: imagen.orientation,
    );
  }

  /// Los diagramas de las notas, por su código.
  final _diagramas = <String, ({DibujoDiagrama dibujo, Adjunto imagen})>{};

  /// Dibuja los diagramas que haya en [nodos]. Hay que llamarlo antes de
  /// [componer], que no puede esperar a que se pinten.
  Future<void> prepararDiagramas(Iterable<md.Node> nodos) async {
    for (final nodo in nodos) {
      if (nodo is! md.Element) continue;
      if (nodo.tag != 'pre') {
        await prepararDiagramas(nodo.children ?? const []);
      } else if (!_diagramas.containsKey(nodo.textContent)) {
        final dibujo = diagramaDe(nodo);
        if (dibujo == null) continue;
        _diagramas[nodo.textContent] = (
          dibujo: dibujo,
          imagen: Adjunto.crear(
            'diagrama.png',
            await PinturaDiagrama.png(dibujo),
          ),
        );
      }
    }
  }

  String _diagrama(
    ({DibujoDiagrama dibujo, Adjunto imagen}) diagrama,
    _Sitio sitio,
  ) {
    final (:dibujo, :imagen) = diagrama;
    final ruta = 'media/${imagen.id}.png';
    _medios[ruta] = imagen;
    final escala = [
      1.0,
      sitio.libre / (dibujo.ancho * 15),
      _altoUtil * .8 / (dibujo.alto * 15),
    ].reduce(math.min);
    return _dibujo(
      relacion: _parte.relacion('image', ruta),
      nombre: imagen.nombre,
      descripcion: dibujo.descripcion,
      ancho: (dibujo.ancho * 9525 * escala).round(),
      alto: (dibujo.alto * 9525 * escala).round(),
      orientacion: PdfImageOrientation.topLeft,
    );
  }

  /// Una imagen en la línea, de [ancho] por [alto] (en EMU) tal como se ve.
  /// Word no lee el giro que guardan las fotos del teléfono: hay que decirlo.
  String _dibujo({
    required String relacion,
    required String nombre,
    required String descripcion,
    required int ancho,
    required int alto,
    required PdfImageOrientation orientacion,
  }) {
    final (giro, volteada) = switch (orientacion) {
      PdfImageOrientation.topLeft => (0, false),
      PdfImageOrientation.topRight => (0, true),
      PdfImageOrientation.bottomRight => (180, false),
      PdfImageOrientation.bottomLeft => (180, true),
      PdfImageOrientation.leftTop => (270, true),
      PdfImageOrientation.rightTop => (90, false),
      PdfImageOrientation.rightBottom => (90, true),
      PdfImageOrientation.leftBottom => (270, false),
    };
    // Las medidas son las de antes de girar, y el sitio de más se pide aparte.
    final (w, h) = giro % 180 == 0 ? (ancho, alto) : (alto, ancho);
    final sobraAncho = math.max(0, (ancho - w) ~/ 2);
    final sobraAlto = math.max(0, (alto - h) ~/ 2);
    final id = ++_dibujos;
    return '<w:r><w:drawing><wp:inline distT="0" distB="0" distL="0" distR="0"><wp:extent cx="$w" cy="$h"/>'
        '<wp:effectExtent l="$sobraAncho" t="$sobraAlto" r="$sobraAncho" b="$sobraAlto"/>'
        '<wp:docPr id="$id" name="${_x(nombre)}" descr="${_x(descripcion)}"/>'
        '${_grafico(relacion, nombre, id, w, h, '${giro == 0 ? '' : ' rot="${giro * 60000}"'}${volteada ? ' flipH="1"' : ''}')}'
        '</wp:inline></w:drawing></w:r>';
  }

  static String _grafico(
    String relacion,
    String nombre,
    int id,
    int ancho,
    int alto,
    String giro, {
    double? opacidad,
  }) =>
      '<a:graphic><a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/picture"><pic:pic>'
      '<pic:nvPicPr><pic:cNvPr id="$id" name="${_x(nombre)}"/><pic:cNvPicPr/></pic:nvPicPr>'
      '<pic:blipFill><a:blip r:embed="$relacion">${opacidad == null ? '' : '<a:alphaModFix amt="${(opacidad * 100000).round()}"/>'}</a:blip><a:stretch><a:fillRect/></a:stretch></pic:blipFill>'
      '<pic:spPr><a:xfrm$giro><a:off x="0" y="0"/><a:ext cx="$ancho" cy="$alto"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></pic:spPr>'
      '</pic:pic></a:graphicData></a:graphic>';

  /// La marca de agua va en la cabecera, detrás del texto, como la que pone
  /// Word: así se repite en cada página y se quita desde su menú.
  (String, _Parte)? _marcaAgua() {
    final parte = _Parte();
    final String dibujo;
    if (ajustes.imagen case final bytes?) {
      final MemoryImage imagen;
      try {
        imagen = MemoryImage(bytes);
      } catch (_) {
        return null;
      }
      final lado =
          math.min(_pagina.ancho, _pagina.alto) *
          635 *
          ajustes.tamanoMarca.proporcion;
      final (w, h) = (imagen.width ?? 1, imagen.height ?? 1);
      final escala = lado / math.max(w, h);
      final (ancho, alto) = ((w * escala).round(), (h * escala).round());
      String centrada(String eje) =>
          '<wp:position$eje relativeFrom="page"><wp:align>center</wp:align></wp:position$eje>';
      dibujo =
          '<w:drawing><wp:anchor distT="0" distB="0" distL="0" distR="0" simplePos="0" relativeHeight="0" behindDoc="1" locked="0" layoutInCell="0" allowOverlap="1">'
          '<wp:simplePos x="0" y="0"/>${centrada('H')}${centrada('V')}<wp:extent cx="$ancho" cy="$alto"/><wp:effectExtent l="0" t="0" r="0" b="0"/><wp:wrapNone/>'
          '<wp:docPr id="1" name="WordPictureWatermark1"/>'
          '${_grafico(parte.relacion('image', 'media/marca.png'), 'marca.png', 1, ancho, alto, ajustes.girarMarca ? ' rot="${(360 - 36) * 60000}"' : '', opacidad: ajustes.opacidad)}'
          '</wp:anchor></w:drawing>';
    } else if (ajustes.marca case final marca?) {
      // En diagonal ha de caber en lo más estrecho de la página.
      final limite = (math.min(_pagina.ancho, _pagina.alto) - _margen) / 20;
      final proporcion = math.max(1.2, marca.runes.length * .55);
      final alto = math.min(
        150.0,
        limite * math.sqrt2 / (1 + 1 / proporcion) / proporcion,
      );
      dibujo =
          '<w:pict><v:shapetype id="_x0000_t136" coordsize="21600,21600" o:spt="136" adj="10800" path="m@7,l@8,m@5,21600l@6,21600e">'
          '<v:formulas><v:f eqn="sum #0 0 10800"/><v:f eqn="prod #0 2 1"/><v:f eqn="sum 21600 0 @1"/><v:f eqn="sum 0 0 @2"/><v:f eqn="sum 21600 0 @3"/><v:f eqn="if @0 @3 0"/><v:f eqn="if @0 21600 @1"/><v:f eqn="if @0 0 @2"/><v:f eqn="if @0 @4 21600"/><v:f eqn="mid @5 @6"/><v:f eqn="mid @8 @5"/><v:f eqn="mid @7 @8"/><v:f eqn="mid @6 @7"/><v:f eqn="sum @6 0 @5"/></v:formulas>'
          '<v:path textpathok="t" o:connecttype="custom" o:connectlocs="@9,0;@10,10800;@11,21600;@12,10800" o:connectangles="270,180,90,0"/>'
          '<v:textpath on="t" fitshape="t"/><v:handles><v:h position="#0,bottomRight" xrange="6629,14971"/></v:handles><o:lock v:ext="edit" text="t" shapetype="t"/></v:shapetype>'
          '<v:shape id="PowerPlusWaterMarkObject1" o:spid="_x0000_s2049" type="#_x0000_t136" style="position:absolute;margin-left:0;margin-top:0;width:${(alto * proporcion).toStringAsFixed(1)}pt;height:${alto.toStringAsFixed(1)}pt;rotation:315;z-index:-251658752;mso-position-horizontal:center;mso-position-horizontal-relative:margin;mso-position-vertical:center;mso-position-vertical-relative:margin" o:allowincell="f" fillcolor="black" stroked="f">'
          '<v:fill opacity="${ajustes.opacidad}"/><v:textpath style="font-family:&quot;Calibri&quot;;font-size:1pt" string="${_x(marca)}"/></v:shape></w:pict>';
    } else {
      return null;
    }
    return (
      '$_cabeceraXml<w:hdr $_espacios><w:p><w:pPr><w:pStyle w:val="Header"/></w:pPr><w:r><w:rPr><w:noProof/></w:rPr>$dibujo</w:r></w:p></w:hdr>',
      parte,
    );
  }

  static const _configuracion =
      '$_cabeceraXml<w:settings $_espacios><w:zoom w:percent="100"/><w:defaultTabStop w:val="708"/>'
      '<w:footnotePr><w:footnote w:id="-1"/><w:footnote w:id="0"/></w:footnotePr>'
      '<w:compat><w:compatSetting w:name="compatibilityMode" w:uri="http://schemas.microsoft.com/office/word" w:val="15"/></w:compat></w:settings>';

  String _numeracion() {
    String niveles(String Function(int nivel) uno) => [
      for (var nivel = 0; nivel < 9; nivel++)
        '<w:lvl w:ilvl="$nivel"><w:start w:val="1"/>${uno(nivel)}<w:lvlJc w:val="left"/>'
            '<w:pPr><w:ind w:left="${_sangria * (nivel + 1)}" w:hanging="$_sangria"/></w:pPr></w:lvl>',
    ].join();
    return '$_cabeceraXml<w:numbering $_espacios>'
        '<w:abstractNum w:abstractNumId="0"><w:multiLevelType w:val="hybridMultilevel"/>'
        '${niveles((nivel) => '<w:numFmt w:val="bullet"/><w:lvlText w:val="${nivel.isEven ? '•' : '–'}"/>')}</w:abstractNum>'
        '<w:abstractNum w:abstractNumId="1"><w:multiLevelType w:val="hybridMultilevel"/>'
        '${niveles((nivel) => '<w:numFmt w:val="decimal"/><w:lvlText w:val="%${nivel + 1}."/>')}</w:abstractNum>'
        '<w:num w:numId="1"><w:abstractNumId w:val="0"/></w:num>'
        '${[for (final (indice, lista) in _listas.indexed) '<w:num w:numId="${indice + 2}"><w:abstractNumId w:val="1"/>'
              '<w:lvlOverride w:ilvl="${lista.nivel}"><w:startOverride w:val="${lista.inicio}"/></w:lvlOverride></w:num>'].join()}'
        '</w:numbering>';
  }

  String _estilos() {
    final idioma = switch (GestorIdiomas.instancia.actual) {
      'en' => 'en-US',
      'fr' => 'fr-FR',
      'de' => 'de-DE',
      'pt' => 'pt-PT',
      _ => 'es-ES',
    };
    // Los nombres en inglés son los de Word, que los enseña en su idioma.
    String parrafo(
      String id,
      String nombre, {
      String base = 'Normal',
      String? siguiente,
      String propiedades = '',
      String letra = '',
      bool propio = false,
      bool interno = false,
    }) =>
        '<w:style w:type="paragraph"${propio ? ' w:customStyle="1"' : ''} w:styleId="$id"><w:name w:val="${_x(nombre)}"/><w:basedOn w:val="$base"/>'
        '${siguiente == null ? '' : '<w:next w:val="$siguiente"/>'}${interno ? '<w:semiHidden/>' : '<w:qFormat/>'}<w:pPr>$propiedades</w:pPr><w:rPr>$letra</w:rPr></w:style>';
    String tamano(int medios) =>
        '<w:sz w:val="$medios"/><w:szCs w:val="$medios"/>';
    const tamanosTitulo = [36, 30, 26, 24, 22, 22];
    return '$_cabeceraXml<w:styles $_espacios><w:docDefaults><w:rPrDefault><w:rPr>'
        '<w:rFonts w:ascii="Calibri" w:hAnsi="Calibri" w:eastAsia="Calibri" w:cs="Calibri"/>${tamano(22)}<w:lang w:val="$idioma"/></w:rPr></w:rPrDefault>'
        '<w:pPrDefault><w:pPr><w:spacing w:after="140" w:line="276" w:lineRule="auto"/></w:pPr></w:pPrDefault></w:docDefaults>'
        '<w:style w:type="paragraph" w:default="1" w:styleId="Normal"><w:name w:val="Normal"/><w:qFormat/></w:style>'
        '<w:style w:type="character" w:default="1" w:styleId="DefaultParagraphFont"><w:name w:val="Default Paragraph Font"/><w:uiPriority w:val="1"/><w:semiHidden/></w:style>'
        '${parrafo('Title', 'Title', siguiente: 'Normal', propiedades: '<w:keepNext/><w:spacing w:after="200" w:line="240" w:lineRule="auto"/>', letra: '<w:b/><w:bCs/>${tamano(50)}')}'
        '${[for (final (indice, medios) in tamanosTitulo.indexed) parrafo('Heading${indice + 1}', 'heading ${indice + 1}', siguiente: 'Normal', propiedades: '<w:keepNext/><w:keepLines/><w:spacing w:before="${indice < 2 ? 320 : 240}" w:after="100" w:line="252" w:lineRule="auto"/><w:outlineLvl w:val="$indice"/>', letra: '<w:b/><w:bCs/>${indice == 5 ? '<w:color w:val="$_tenue"/>' : ''}${tamano(medios)}')].join()}'
        '${parrafo('Datos', t('Datos de la nota'), propio: true, propiedades: '<w:spacing w:after="320"/>', letra: '<w:color w:val="$_tenue"/>${tamano(18)}')}'
        '${parrafo('ListParagraph', 'List Paragraph', propiedades: '<w:contextualSpacing/>')}'
        '${parrafo('Quote', 'Quote', letra: '<w:color w:val="494453"/>')}'
        '${parrafo('Codigo', t('Código'), propio: true, propiedades: '<w:shd w:val="clear" w:color="auto" w:fill="F5F2FA"/><w:spacing w:before="60" w:after="200" w:line="252" w:lineRule="auto"/>', letra: '<w:rFonts ${_Formato._fuenteMono}/><w:noProof/>${tamano(19)}')}'
        '${parrafo('Celda', t('Celda de tabla'), propio: true, propiedades: '<w:spacing w:before="50" w:after="50" w:line="252" w:lineRule="auto"/>', letra: tamano(20))}'
        '${parrafo('TrasTabla', 'Notekat tabla', propio: true, interno: true, propiedades: '<w:spacing w:after="60" w:line="120" w:lineRule="exact"/>', letra: tamano(8))}'
        '${parrafo('Marcador', 'Notekat marcador', propio: true, interno: true, propiedades: '<w:spacing w:after="0" w:line="20" w:lineRule="exact"/>', letra: tamano(2))}'
        '${parrafo('Separador', t('Línea divisoria'), propio: true, propiedades: '<w:pBdr><w:bottom w:val="single" w:sz="6" w:space="1" w:color="$_gris"/></w:pBdr><w:spacing w:after="200" w:line="120" w:lineRule="exact"/>')}'
        '${parrafo('Incrustada', t('Nota incrustada'), propio: true, siguiente: 'Normal', propiedades: '<w:keepNext/><w:spacing w:after="80"/>', letra: '<w:b/><w:bCs/><w:color w:val="$_acento"/>${tamano(19)}')}'
        '${parrafo('Header', 'header')}'
        '${parrafo('Footer', 'footer', propiedades: '<w:spacing w:after="0"/><w:jc w:val="right"/>', letra: '<w:color w:val="$_tenue"/>${tamano(16)}')}'
        '${parrafo('FootnoteText', 'footnote text', propiedades: '<w:spacing w:after="40" w:line="240" w:lineRule="auto"/>', letra: tamano(18))}'
        '<w:style w:type="character" w:styleId="FootnoteReference"><w:name w:val="footnote reference"/><w:rPr><w:vertAlign w:val="superscript"/></w:rPr></w:style>'
        '<w:style w:type="character" w:styleId="Hyperlink"><w:name w:val="Hyperlink"/><w:rPr><w:color w:val="$_acento"/><w:u w:val="single"/></w:rPr></w:style>'
        '</w:styles>';
  }
}
