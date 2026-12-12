import 'dart:convert';
import 'dart:math' as math;

import 'package:archive/archive.dart';
import 'package:flutter/services.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pdf;
import 'package:xml/xml.dart';

import '../dominio/coloreado_codigo.dart';
import '../dominio/formatos_markdown.dart';
import '../dominio/nota.dart';
import '../idiomas/gestor_idiomas.dart';
import 'ajustes_exportacion.dart';
import '../dominio/adjunto.dart';
import 'exportacion_pdf.dart';
import 'plugin_notekat.dart';

export 'plugin_notekat.dart';

enum FormatoExportacion { markdown, html, pdf, ods }

class ArchivoExportado {
  const ArchivoExportado(this.nombre, this.tipoMime, this.bytes);
  final String nombre;
  final String tipoMime;
  final Uint8List bytes;
}

class PluginExportacion extends PluginNotekat {
  const PluginExportacion();

  @override
  String get identificador => 'exportacion';
  @override
  String get nombre => 'Exportación de notas';
  @override
  String get descripcion => 'Exporta tus notas a Markdown, HTML, PDF y ODS.';
  @override
  String get ayudaActivacion =>
      'Haz clic derecho sobre una nota y elige «Exportar a…». En móvil, mantén pulsada la nota o usa su botón de opciones.';
  @override
  bool get tieneAjustes => true;

  /// Sin las imágenes de la marca, que son de cada cual y pueden ser
  /// grandes.
  @override
  Map<String, Object> get ajustesExportables => {
    for (final ajuste in AjustesExportacion.predeterminados.entries)
      if (!ajuste.key.startsWith('exp_marca_imagen')) ajuste.key: ajuste.value,
  };
  @override
  String get tituloAjustes => 'Exportación';
  @override
  bool estaHabilitado(Map<String, dynamic> preferencias) =>
      preferencias[clavePreferencia] as bool? ?? true;

  static String nombreFormato(FormatoExportacion formato) =>
      formato == FormatoExportacion.markdown
      ? 'Markdown'
      : formato.name.toUpperCase();

  /// Si [exportar] entregará un ZIP. Con adjuntos, casi siempre: el
  /// documento los enlaza y viajan a su lado. El PDF es la excepción cuando
  /// todos son imágenes PNG o JPEG que ya lleva dentro.
  bool saleComoZip(
    List<Nota> notas,
    FormatoExportacion formato, {
    List<Adjunto> adjuntos = const [],
  }) {
    final ids = notas.expand((nota) => nota.idsAdjuntos).toSet();
    if (ids.isEmpty) {
      return formato == FormatoExportacion.markdown && notas.length > 1;
    }
    if (formato != FormatoExportacion.pdf) return true;
    final imprimibles = {
      for (final adjunto in adjuntos)
        if (MaquetaPdf.esImprimible(adjunto)) adjunto.id,
    };
    if (!ids.every(imprimibles.contains)) return true;
    final incrustables = {
      for (final nota in notas)
        if (nota.idsAdjuntos.isNotEmpty)
          ...MaquetaPdf.imagenesIncrustables(_analizar(nota.contenido)),
    };
    return !ids.every(incrustables.contains);
  }

  /// El formato tal como sale en el menú, con el tipo de archivo que se
  /// obtendrá: «HTML (ZIP con adjuntos)».
  String etiquetaFormato(
    FormatoExportacion formato,
    List<Nota> notas, {
    List<Adjunto> adjuntos = const [],
  }) {
    final nombre = nombreFormato(formato);
    if (!saleComoZip(notas, formato, adjuntos: adjuntos)) return nombre;
    return t(
      notas.any((nota) => nota.idsAdjuntos.isNotEmpty)
          ? '{formato} (ZIP con adjuntos)'
          : '{formato} (ZIP)',
      {'formato': nombre},
    );
  }

  Future<ArchivoExportado> exportar(
    List<Nota> notas,
    FormatoExportacion formato, {
    List<Adjunto> adjuntos = const [],
    AjustesExportacion ajustes = const AjustesExportacion(),
  }) async {
    if (notas.isEmpty) throw ArgumentError(t('Selecciona al menos una nota.'));
    final ids = notas.expand((n) => n.idsAdjuntos).toSet();
    final archivos = {
      for (final a in adjuntos)
        if (ids.contains(a.id)) a.id: a,
    };
    if (archivos.length < ids.length) {
      throw FormatException(t('Faltan adjuntos de estas notas.'));
    }
    final ArchivoExportado documento;
    if (formato == FormatoExportacion.pdf) {
      // El PDF lleva dentro las imágenes que puede imprimir. Si están todos
      // los adjuntos, sobra el ZIP; si no, el resto viaja a su lado.
      final (bytes, incrustados) = await _pdf(notas, ajustes, archivos);
      documento = ArchivoExportado(
        '${_nombreArchivo(notas)}.pdf',
        'application/pdf',
        bytes,
      );
      if (ids.every(incrustados.contains)) return documento;
    } else if (ids.isEmpty) {
      return _documento(notas, formato, ajustes);
    } else {
      final portables = notas.map((nota) {
        var texto = nota.contenido;
        for (final id in nota.idsAdjuntos) {
          final adjunto = archivos[id]!;
          texto = texto.replaceAll(adjunto.enlace, adjunto.enlaceExportado);
        }
        return nota.copiar(contenido: texto);
      }).toList();
      documento = await _documento(portables, formato, ajustes);
    }
    final paquete = documento.tipoMime == 'application/zip'
        ? ZipDecoder().decodeBytes(documento.bytes)
        : (Archive()..addFile(
            ArchiveFile(
              documento.nombre,
              documento.bytes.length,
              documento.bytes,
            ),
          ));
    for (final adjunto in archivos.values) {
      paquete.addFile(
        ArchiveFile(adjunto.rutaExportada, adjunto.bytes.length, adjunto.bytes),
      );
    }
    final nombre = documento.nombre.replaceFirst(RegExp(r'\.[^.]+$'), '');
    return ArchivoExportado(
      '$nombre.zip',
      'application/zip',
      Uint8List.fromList(ZipEncoder().encode(paquete)),
    );
  }

  static final _noPermitidos = RegExp(r'[<>:"/\\|?*\x00-\x1F]');

  String _nombreArchivo(List<Nota> notas) => notas.length == 1
      ? notas.first.titulo.replaceAll(_noPermitidos, '_')
      : 'Notekat';

  /// El documento sin adjuntos aparte: sus enlaces ya son relativos.
  Future<ArchivoExportado> _documento(
    List<Nota> notas,
    FormatoExportacion formato,
    AjustesExportacion ajustes,
  ) async {
    final nombre = _nombreArchivo(notas);
    switch (formato) {
      case FormatoExportacion.markdown:
        if (notas.length == 1) {
          return ArchivoExportado(
            '$nombre.md',
            'text/markdown',
            Uint8List.fromList(utf8.encode(notas.first.contenido)),
          );
        }
        final archivo = Archive();
        for (final nota in notas) {
          final titulo = nota.titulo.replaceAll(_noPermitidos, '_');
          archivo.addFile(
            ArchiveFile.string('$titulo-${nota.id}.md', nota.contenido),
          );
        }
        return ArchivoExportado(
          '$nombre.zip',
          'application/zip',
          Uint8List.fromList(ZipEncoder().encode(archivo)),
        );
      case FormatoExportacion.html:
        final anclas = indiceTitulos(
          notas.map((nota) => (id: nota.id, titulo: nota.titulo)),
        );
        final idioma = _escapar(GestorIdiomas.instancia.actual);
        final contenido =
            '<!doctype html><html lang="$idioma"><head><meta charset="utf-8">'
            '<meta name="viewport" content="width=device-width,initial-scale=1">'
            '<meta http-equiv="Content-Security-Policy" content="default-src \'none\'; style-src \'unsafe-inline\'; img-src \'self\'${ajustes.imagen == null ? '' : ' data:'}">'
            '<title>${_escapar(nombre)}</title><style>body{font:16px/1.8 system-ui;max-width:850px;margin:48px auto;padding:24px;color:#262330}'
            'h1,h2,h3{line-height:1.3}article{margin-bottom:64px}pre,blockquote{padding:18px;background:#f5f2fa;border-radius:8px}'
            'pre{white-space:pre-wrap}img{max-width:100%;height:auto}a{color:#7051b8}table{border-collapse:collapse}td,th{border:1px solid #ddd;padding:10px}'
            '.notas-pie{margin-top:32px;padding-top:8px;border-top:1px solid #ddd;font-size:14px}sup a{text-decoration:none}'
            '${_estiloMarca(ajustes)}</style></head><body>${_marcaHtml(ajustes)}'
            '${notas.map((nota) => '<article id="${_escapar(nota.id)}">${ajustes.titulo ? '<h1>${_escapar(nota.titulo)}</h1>' : ''}${ajustes.datos ? '<p class="datos">${_escapar(_datos(nota))}</p>' : ''}${_htmlSeguro(_analizar(nota.contenido), anclas, nota: nota.id)}</article>').join()}'
            '</body></html>';
        return ArchivoExportado(
          '$nombre.html',
          'text/html',
          Uint8List.fromList(utf8.encode(contenido)),
        );
      case FormatoExportacion.pdf:
        return ArchivoExportado(
          '$nombre.pdf',
          'application/pdf',
          (await _pdf(notas, ajustes, const {})).$1,
        );
      case FormatoExportacion.ods:
        return ArchivoExportado(
          '$nombre.ods',
          'application/vnd.oasis.opendocument.spreadsheet',
          _ods(notas),
        );
    }
  }

  List<md.Node> _analizar(String contenido) =>
      FormatosMarkdown.analizar(contenido);

  String _escapar(String texto) => const HtmlEscape().convert(texto);

  /// Fuera del código, cada salto de línea se ve como en la lectura. Los
  /// enlaces `[[Título]]` a otra nota del archivo llevan a su `<article>`;
  /// [anclas] relaciona cada título, en minúsculas, con el id de su nota.
  /// Las notas al pie de cada [nota] llevan su id delante, para que no se
  /// crucen con las de otra del mismo archivo.
  String _htmlSeguro(
    List<md.Node> nodos,
    Map<String, String> anclas, {
    bool codigo = false,
    String nota = '',
  }) => nodos.map((nodo) {
    if (nodo is md.Text) {
      final texto = _escapar(nodo.text);
      return codigo ? texto : texto.replaceAll('\n', '<br>');
    }
    if (nodo is! md.Element) return '';
    // El código de un bloque con lenguaje sale en colores, como al leerlo.
    final lenguaje = codigo && nodo.tag == 'code'
        ? ColoreadoCodigo.lenguaje(nodo.attributes['class'])
        : null;
    if (ColoreadoCodigo.conoce(lenguaje)) {
      return '<code>${_codigoEnColores(nodo.textContent, lenguaje!)}</code>';
    }
    const permitidas = {
      'p',
      'h1',
      'h2',
      'h3',
      'h4',
      'h5',
      'h6',
      'strong',
      'em',
      'del',
      'mark',
      'u',
      'blockquote',
      'ul',
      'ol',
      'li',
      'pre',
      'code',
      'table',
      'thead',
      'tbody',
      'tr',
      'th',
      'td',
      'a',
      'hr',
      'br',
      'input',
      'img',
      'sup',
      'section',
    };
    // Una nota incrustada queda como un párrafo con su enlace.
    if (nodo.tag == NotaIncrustada.etiqueta) {
      return '<p>${_htmlSeguro(nodo.children ?? [], anclas, nota: nota)}</p>';
    }
    if (!permitidas.contains(nodo.tag)) return _escapar(nodo.textContent);
    if (nodo.tag == 'input') {
      return nodo.attributes.containsKey('checked') ? '[x] ' : '[ ] ';
    }
    if (nodo.tag == 'br' || nodo.tag == 'hr') return '<${nodo.tag}>';
    if (nodo.tag == 'img') {
      final origen = nodo.attributes['src'] ?? '';
      return _rutaAdjunto(origen)
          ? '<img src="${_escapar(origen)}" alt="${_escapar(nodo.attributes['alt'] ?? '')}">'
          : _escapar(nodo.attributes['alt'] ?? '');
    }
    var atributos = '';
    // Las notas al pie: la lista del final y los enlaces de ida y vuelta.
    String propio(String id) => _escapar('$nota-$id');
    if (nodo.tag == 'section') atributos = ' class="notas-pie"';
    final idPie = nodo.attributes['id'] ?? '';
    if (nodo.tag == 'li' && idPie.startsWith('fn-')) {
      atributos = ' id="${propio(idPie)}"';
    }
    final enlacePie = nodo.attributes['href'] ?? '';
    if (nodo.tag == 'a' && NotasAlPie.esEnlace(enlacePie)) {
      atributos = ' href="#${propio(enlacePie.substring(1))}"';
      if (nodo.attributes['id'] case final id?) {
        atributos += ' id="${propio(id)}"';
      }
    } else if (nodo.tag == 'a') {
      final enlace = nodo.attributes['href'] ?? '';
      final uri = Uri.tryParse(enlace);
      final interno = enlace.startsWith('notekat:')
          ? anclaInterna(anclas, enlace)
          : null;
      if (interno != null) {
        atributos = ' href="#${_escapar(Uri.encodeComponent(interno))}"';
      } else if (uri != null &&
          ({'http', 'https', 'mailto'}.contains(uri.scheme) ||
              _rutaAdjunto(enlace))) {
        atributos = ' href="${_escapar(enlace)}" rel="noopener noreferrer"';
      }
    }
    return '<${nodo.tag}$atributos>${_htmlSeguro(nodo.children ?? [], anclas, codigo: codigo || nodo.tag == 'pre', nota: nota)}</${nodo.tag}>';
  }).join();

  /// Los mismos colores que la lectura con el tema claro.
  static const _coloresCodigo = {
    TipoFicha.palabraClave: 'color:#cf222e',
    TipoFicha.literal: 'color:#0550ae',
    TipoFicha.cadena: 'color:#0a3069',
    TipoFicha.numero: 'color:#0550ae',
    TipoFicha.comentario: 'color:#6e7781;font-style:italic',
    TipoFicha.funcion: 'color:#8250df',
    TipoFicha.tipo: 'color:#953800',
    TipoFicha.propiedad: 'color:#0550ae',
    TipoFicha.etiqueta: 'color:#116329',
  };

  String _codigoEnColores(String codigo, String lenguaje) => [
    for (final ficha in ColoreadoCodigo.fichas(codigo, lenguaje))
      if (_coloresCodigo[ficha.tipo] case final estilo?)
        '<span style="$estilo">${_escapar(ficha.texto)}</span>'
      else
        _escapar(ficha.texto),
  ].join();

  bool _rutaAdjunto(String ruta) =>
      RegExp(r'^adjuntos/[a-f0-9]{64}/[^/]+$').hasMatch(ruta);

  /// Se repite en cada página al imprimir y no estorba al seleccionar.
  String _estiloMarca(AjustesExportacion ajustes) {
    final marca = ajustes.marca;
    if (ajustes.imagen != null) {
      return '.datos{color:#6b6573}'
          '.marca{position:fixed;inset:0;display:flex;align-items:center;justify-content:center;pointer-events:none;user-select:none;z-index:-1;overflow:hidden}'
          '.marca img{width:${(ajustes.tamanoMarca.proporcion * 100).round()}vmin;max-height:85vh;object-fit:contain;opacity:${ajustes.opacidad}${ajustes.girarMarca ? ';transform:rotate(-35deg)' : ''}}';
    }
    if (marca == null) return ajustes.datos ? '.datos{color:#6b6573}' : '';
    final tamano = (100 / math.max(1, marca.runes.length)).clamp(2, 14);
    return '.datos{color:#6b6573}'
        '.marca{position:fixed;inset:0;display:flex;align-items:center;justify-content:center;pointer-events:none;user-select:none;z-index:-1;overflow:hidden}'
        '.marca span{transform:rotate(-35deg);white-space:nowrap;font-weight:700;font-size:${tamano.toStringAsFixed(1)}vw;color:rgba(0,0,0,${ajustes.opacidad})}';
  }

  String _marcaHtml(AjustesExportacion ajustes) => ajustes.imagen != null
      ? '<div class="marca" aria-hidden="true"><img alt="" src="data:image/png;base64,${base64Encode(ajustes.imagen!)}"></div>'
      : ajustes.marca == null
      ? ''
      : '<div class="marca" aria-hidden="true"><span>${_escapar(ajustes.marca!)}</span></div>';

  String _datos(Nota nota) {
    final fecha = nota.modificadaEl.toLocal();
    String dos(int n) => n.toString().padLeft(2, '0');
    return [
      if (nota.carpeta.isNotEmpty) nota.carpeta,
      if (nota.etiquetas.isNotEmpty)
        nota.etiquetas.map((etiqueta) => '#$etiqueta').join(' '),
      '${fecha.year}-${dos(fecha.month)}-${dos(fecha.day)}',
    ].join(' · ');
  }

  /// El PDF y los adjuntos que lleva dentro como imagen.
  Future<(Uint8List, Set<String>)> _pdf(
    List<Nota> notas,
    AjustesExportacion ajustes,
    Map<String, Adjunto> adjuntos,
  ) async {
    final fuentes = await FuentesPdf.obtener();
    final fuente = fuentes.texto;
    final documento = pdf.Document(
      title: notas.length == 1 ? notas.first.titulo : 'Notekat',
      author: 'Notekat',
    );
    final papel = switch (ajustes.papel) {
      PapelExportacion.a4 => PdfPageFormat.a4,
      PapelExportacion.a5 => PdfPageFormat.a5,
      PapelExportacion.carta => PdfPageFormat.letter,
    };
    final pagina = ajustes.horizontal ? papel.landscape : papel;
    const margen = 42.0;
    final maqueta = MaquetaPdf(
      fuentes: fuentes,
      texto: fuente,
      mono: fuentes.mono,
      adjuntos: adjuntos,
      anclas: {
        for (final MapEntry(:key, :value) in indiceTitulos(
          notas.map((nota) => (id: nota.id, titulo: nota.titulo)),
        ).entries)
          key: MaquetaPdf.anclaDe(value),
      },
      // Deja sitio al pie y a algo de texto en la misma página.
      altoImagen: (pagina.height - 2 * margen) * .7,
    );
    final bytes = ajustes.imagen;
    final imagen = bytes == null ? null : pdf.MemoryImage(bytes);
    for (final nota in notas) {
      documento.addPage(
        pdf.MultiPage(
          pageTheme: pdf.PageTheme(
            pageFormat: pagina,
            theme: pdf.ThemeData.withFont(
              base: fuente,
              bold: fuente,
              italic: fuente,
              boldItalic: fuente,
            ),
            margin: const pdf.EdgeInsets.all(margen),
            buildBackground: imagen != null
                ? (_) => _imagenPdf(ajustes, imagen)
                : ajustes.marca == null
                ? null
                : (_) => _marcaPdf(ajustes),
          ),
          maxPages: 500,
          footer: !ajustes.paginas
              ? null
              : (contexto) => pdf.Align(
                  alignment: pdf.Alignment.centerRight,
                  child: pdf.Text(
                    'Notekat · ${contexto.pageNumber}',
                    style: const pdf.TextStyle(
                      fontSize: 8,
                      color: PdfColors.grey,
                    ),
                  ),
                ),
          build: (_) => [
            maqueta.titulo(nota.id, ajustes.titulo ? nota.titulo : null),
            if (ajustes.datos) ...[
              pdf.SizedBox(height: 6),
              pdf.Text(
                _datos(nota),
                style: const pdf.TextStyle(
                  fontSize: 9,
                  color: PdfColors.grey700,
                ),
              ),
            ],
            if (ajustes.titulo || ajustes.datos) pdf.SizedBox(height: 20),
            ...maqueta.bloques(_analizar(nota.contenido)),
          ],
        ),
      );
    }
    final resultado = await documento.save();
    return (resultado, maqueta.incrustados);
  }

  pdf.Widget _imagenPdf(AjustesExportacion ajustes, pdf.ImageProvider imagen) =>
      pdf.FullPage(
        ignoreMargins: true,
        child: pdf.LayoutBuilder(
          builder: (_, limites) {
            final lado =
                math.min(limites!.maxWidth, limites.maxHeight) *
                ajustes.tamanoMarca.proporcion;
            final contenido = pdf.Opacity(
              opacity: ajustes.opacidad,
              child: pdf.SizedBox(
                width: lado,
                height: lado,
                child: pdf.Image(imagen, fit: pdf.BoxFit.contain),
              ),
            );
            return pdf.Center(
              child: ajustes.girarMarca
                  ? pdf.Transform.rotate(angle: math.pi / 5, child: contenido)
                  : contenido,
            );
          },
        ),
      );

  pdf.Widget _marcaPdf(AjustesExportacion ajustes) => pdf.FullPage(
    ignoreMargins: true,
    child: pdf.Padding(
      padding: const pdf.EdgeInsets.all(50),
      child: pdf.FittedBox(
        child: pdf.Transform.rotateBox(
          angle: math.pi / 5,
          child: pdf.Opacity(
            opacity: ajustes.opacidad,
            // Los márgenes evitan que una marca corta salga enorme.
            child: pdf.Padding(
              padding: const pdf.EdgeInsets.all(24),
              child: pdf.Text(
                ajustes.marca!,
                style: const pdf.TextStyle(
                  fontSize: 40,
                  color: PdfColors.black,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Uint8List _ods(List<Nota> notas) {
    final constructor = XmlBuilder();
    constructor.processing('xml', 'version="1.0" encoding="UTF-8"');
    constructor.element(
      'office:document-content',
      attributes: {
        'xmlns:office': 'urn:oasis:names:tc:opendocument:xmlns:office:1.0',
        'xmlns:table': 'urn:oasis:names:tc:opendocument:xmlns:table:1.0',
        'xmlns:text': 'urn:oasis:names:tc:opendocument:xmlns:text:1.0',
        'office:version': '1.3',
      },
      nest: () => constructor.element(
        'office:body',
        nest: () => constructor.element(
          'office:spreadsheet',
          nest: () => constructor.element(
            'table:table',
            attributes: {'table:name': t('Notas')},
            nest: () {
              final filas = [
                [
                  t('Título'),
                  t('Carpeta'),
                  t('Contenido Markdown'),
                  t('Etiquetas'),
                  t('Modificada'),
                ],
                ...notas.map(
                  (nota) => [
                    nota.titulo,
                    nota.carpeta,
                    nota.contenido,
                    nota.etiquetas.join(', '),
                    nota.modificadaEl.toIso8601String(),
                  ],
                ),
              ];
              for (final fila in filas) {
                constructor.element(
                  'table:table-row',
                  nest: () {
                    for (final celda in fila) {
                      constructor.element(
                        'table:table-cell',
                        attributes: {'office:value-type': 'string'},
                        nest: () {
                          for (final linea in celda.split('\n')) {
                            constructor.element(
                              'text:p',
                              nest: () => constructor.text(linea),
                            );
                          }
                        },
                      );
                    }
                  },
                );
              }
            },
          ),
        ),
      ),
    );
    final archivo = Archive();
    archivo.addFile(
      ArchiveFile.string(
        'mimetype',
        'application/vnd.oasis.opendocument.spreadsheet',
      )..compression = CompressionType.none,
    );
    archivo.addFile(
      ArchiveFile.string(
        'content.xml',
        constructor.buildDocument().toXmlString(),
      ),
    );
    archivo.addFile(
      ArchiveFile.string(
        'META-INF/manifest.xml',
        '<?xml version="1.0" encoding="UTF-8"?>'
            '<manifest:manifest xmlns:manifest="urn:oasis:names:tc:opendocument:xmlns:manifest:1.0" manifest:version="1.3">'
            '<manifest:file-entry manifest:full-path="/" manifest:media-type="application/vnd.oasis.opendocument.spreadsheet"/>'
            '<manifest:file-entry manifest:full-path="content.xml" manifest:media-type="text/xml"/>'
            '</manifest:manifest>',
      ),
    );
    return Uint8List.fromList(ZipEncoder().encode(archivo));
  }
}
