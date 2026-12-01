import 'dart:convert';
import 'dart:math' as math;

import 'package:archive/archive.dart';
import 'package:flutter/services.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pdf;
import 'package:xml/xml.dart';

import '../dominio/formatos_markdown.dart';
import '../dominio/nota.dart';
import 'ajustes_exportacion.dart';
import '../dominio/adjunto.dart';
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

  /// Sin la imagen de la marca, que es de cada cual y puede ser grande.
  @override
  Map<String, Object> get ajustesExportables => {
    for (final ajuste in AjustesExportacion.predeterminados.entries)
      if (ajuste.key != 'exp_marca_imagen') ajuste.key: ajuste.value,
  };
  @override
  String get tituloAjustes => 'Exportación';
  @override
  bool estaHabilitado(Map<String, dynamic> preferencias) =>
      preferencias[clavePreferencia] as bool? ?? true;

  Future<ArchivoExportado> exportar(
    List<Nota> notas,
    FormatoExportacion formato, {
    List<Adjunto> adjuntos = const [],
    AjustesExportacion ajustes = const AjustesExportacion(),
  }) async {
    if (notas.isEmpty) throw ArgumentError('Selecciona al menos una nota.');
    final ids = notas.expand((n) => n.idsAdjuntos).toSet();
    if (ids.isNotEmpty) {
      final archivos = {for (final a in adjuntos) a.id: a};
      if (!ids.every(archivos.containsKey)) {
        throw const FormatException('Faltan adjuntos de estas notas.');
      }
      final portables = notas.map((nota) {
        var texto = nota.contenido;
        for (final id in nota.idsAdjuntos) {
          final adjunto = archivos[id]!;
          texto = texto.replaceAll(adjunto.enlace, adjunto.enlaceExportado);
        }
        return nota.copiar(contenido: texto);
      }).toList();
      final documento = await exportar(portables, formato, ajustes: ajustes);
      final paquete = documento.tipoMime == 'application/zip'
          ? ZipDecoder().decodeBytes(documento.bytes)
          : (Archive()..addFile(
              ArchiveFile(
                documento.nombre,
                documento.bytes.length,
                documento.bytes,
              ),
            ));
      for (final id in ids) {
        final adjunto = archivos[id]!;
        paquete.addFile(
          ArchiveFile(
            adjunto.rutaExportada,
            adjunto.bytes.length,
            adjunto.bytes,
          ),
        );
      }
      final nombre = documento.nombre.replaceFirst(RegExp(r'\.[^.]+$'), '');
      return ArchivoExportado(
        '$nombre.zip',
        'application/zip',
        Uint8List.fromList(ZipEncoder().encode(paquete)),
      );
    }
    final nombre = notas.length == 1
        ? notas.first.titulo.replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1F]'), '_')
        : 'Notekat';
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
          final titulo = nota.titulo.replaceAll(
            RegExp(r'[<>:"/\\|?*\x00-\x1F]'),
            '_',
          );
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
        final contenido =
            '<!doctype html><html lang="es"><head><meta charset="utf-8">'
            '<meta name="viewport" content="width=device-width,initial-scale=1">'
            '<meta http-equiv="Content-Security-Policy" content="default-src \'none\'; style-src \'unsafe-inline\'; img-src \'self\'${ajustes.imagen == null ? '' : ' data:'}">'
            '<title>${_escapar(nombre)}</title><style>body{font:16px/1.8 system-ui;max-width:850px;margin:48px auto;padding:24px;color:#262330}'
            'h1,h2,h3{line-height:1.3}article{margin-bottom:64px}pre,blockquote{padding:18px;background:#f5f2fa;border-radius:8px}'
            'pre{white-space:pre-wrap}img{max-width:100%;height:auto}a{color:#7051b8}table{border-collapse:collapse}td,th{border:1px solid #ddd;padding:10px}'
            '${_estiloMarca(ajustes)}</style></head><body>${_marcaHtml(ajustes)}'
            '${notas.map((nota) => '<article id="${nota.id}">${ajustes.titulo ? '<h1>${_escapar(nota.titulo)}</h1>' : ''}${ajustes.datos ? '<p class="datos">${_escapar(_datos(nota))}</p>' : ''}${_htmlSeguro(_analizar(nota.contenido))}</article>').join()}'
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
          await _pdf(notas, ajustes),
        );
      case FormatoExportacion.ods:
        return ArchivoExportado(
          '$nombre.ods',
          'application/vnd.oasis.opendocument.spreadsheet',
          _ods(notas),
        );
    }
  }

  List<md.Node> _analizar(String contenido) => md.Document(
    extensionSet: md.ExtensionSet.gitHubFlavored,
    inlineSyntaxes: FormatosMarkdown.enLinea,
    encodeHtml: false,
  ).parseLines(const LineSplitter().convert(contenido));

  /// Texto sin formato que conserva los saltos de línea.
  String _texto(md.Node nodo) => nodo is! md.Element
      ? nodo.textContent
      : nodo.tag == 'br'
      ? '\n'
      : (nodo.children ?? const <md.Node>[]).map(_texto).join();

  String _escapar(String texto) => const HtmlEscape().convert(texto);

  /// Fuera del código, cada salto de línea se ve como en la lectura.
  String _htmlSeguro(List<md.Node> nodos, {bool codigo = false}) => nodos.map((
    nodo,
  ) {
    if (nodo is md.Text) {
      final texto = _escapar(nodo.text);
      return codigo ? texto : texto.replaceAll('\n', '<br>');
    }
    if (nodo is! md.Element) return '';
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
    };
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
    if (nodo.tag == 'a') {
      final enlace = nodo.attributes['href'] ?? '';
      final uri = Uri.tryParse(enlace);
      if (uri != null &&
          ({'http', 'https', 'mailto'}.contains(uri.scheme) ||
              _rutaAdjunto(enlace))) {
        atributos = ' href="${_escapar(enlace)}" rel="noopener noreferrer"';
      }
    }
    return '<${nodo.tag}$atributos>${_htmlSeguro(nodo.children ?? [], codigo: codigo || nodo.tag == 'pre')}</${nodo.tag}>';
  }).join();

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

  Future<Uint8List> _pdf(List<Nota> notas, AjustesExportacion ajustes) async {
    final fuente = pdf.Font.ttf(
      await rootBundle.load('recursos/fuentes/Inter.ttf'),
    );
    final mono = pdf.Font.ttf(
      await rootBundle.load('recursos/fuentes/JetBrainsMono.ttf'),
    );
    final documento = pdf.Document(
      title: notas.length == 1 ? notas.first.titulo : 'Notekat',
      author: 'Notekat',
    );
    final papel = switch (ajustes.papel) {
      PapelExportacion.a4 => PdfPageFormat.a4,
      PapelExportacion.a5 => PdfPageFormat.a5,
      PapelExportacion.carta => PdfPageFormat.letter,
    };
    final bytes = ajustes.imagen;
    final imagen = bytes == null ? null : pdf.MemoryImage(bytes);
    for (final nota in notas) {
      documento.addPage(
        pdf.MultiPage(
          pageTheme: pdf.PageTheme(
            pageFormat: ajustes.horizontal ? papel.landscape : papel,
            theme: pdf.ThemeData.withFont(
              base: fuente,
              bold: fuente,
              italic: fuente,
              boldItalic: fuente,
            ),
            margin: const pdf.EdgeInsets.all(42),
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
            if (ajustes.titulo)
              pdf.Text(
                nota.titulo,
                style: pdf.TextStyle(
                  fontSize: 25,
                  fontWeight: pdf.FontWeight.bold,
                ),
              ),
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
            ..._bloquesPdf(_analizar(nota.contenido), mono),
          ],
        ),
      );
    }
    return documento.save();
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

  List<pdf.Widget> _bloquesPdf(List<md.Node> nodos, pdf.Font mono) {
    final resultado = <pdf.Widget>[];
    for (final nodo in nodos) {
      if (nodo is! md.Element) {
        resultado.add(pdf.Paragraph(text: _texto(nodo)));
        continue;
      }
      if (RegExp(r'^h[1-6]$').hasMatch(nodo.tag)) {
        resultado.add(
          pdf.Header(
            level: int.parse(nodo.tag.substring(1)) - 1,
            text: nodo.textContent,
          ),
        );
      } else if (nodo.tag == 'ul' || nodo.tag == 'ol') {
        var numero = 0;
        for (final hijo in nodo.children ?? <md.Node>[]) {
          resultado.add(
            pdf.Paragraph(
              text:
                  '${nodo.tag == 'ol' ? '${++numero}.' : '•'} ${_texto(hijo)}',
            ),
          );
        }
      } else if (nodo.tag == 'pre') {
        for (final linea in nodo.textContent.split('\n')) {
          resultado.add(
            pdf.Text(linea, style: pdf.TextStyle(font: mono, fontSize: 9)),
          );
        }
        resultado.add(pdf.SizedBox(height: 12));
      } else if (nodo.tag == 'table') {
        final filas = <List<String>>[];
        void recorrer(md.Node n) {
          if (n is md.Element && n.tag == 'tr') {
            filas.add(
              (n.children ?? []).map((celda) => celda.textContent).toList(),
            );
          } else if (n is md.Element) {
            for (final hijo in n.children ?? <md.Node>[]) {
              recorrer(hijo);
            }
          }
        }

        recorrer(nodo);
        if (filas.isNotEmpty) {
          resultado.add(
            pdf.TableHelper.fromTextArray(
              headers: filas.first,
              data: filas.skip(1).toList(),
              cellStyle: const pdf.TextStyle(fontSize: 9),
            ),
          );
        }
      } else if (nodo.tag == 'hr') {
        resultado.add(pdf.Divider());
      } else {
        resultado.add(
          pdf.Paragraph(
            text: _texto(nodo),
            style: const pdf.TextStyle(fontSize: 11, lineSpacing: 4),
          ),
        );
      }
    }
    return resultado;
  }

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
            attributes: {'table:name': 'Notas'},
            nest: () {
              final filas = [
                [
                  'Título',
                  'Carpeta',
                  'Contenido Markdown',
                  'Etiquetas',
                  'Modificada',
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
