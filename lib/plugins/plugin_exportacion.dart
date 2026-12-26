import 'dart:convert';
import 'dart:math' as math;

import 'package:archive/archive.dart';
import 'package:flutter/services.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pdf;
import 'package:xml/xml.dart';

import '../dominio/aviso_destacado.dart';
import '../dominio/color_resaltado.dart';
import '../dominio/coloreado_codigo.dart';
import '../dominio/formatos_markdown.dart';
import '../dominio/nota.dart';
import '../idiomas/gestor_idiomas.dart';
import 'diagrama_exportado.dart';
import 'ajustes_exportacion.dart';
import '../dominio/adjunto.dart';
import 'exportacion_docx.dart';
import 'exportacion_pdf.dart';
import 'incrustaciones_exportacion.dart';
import 'plugin_notekat.dart';

export 'plugin_notekat.dart';

enum FormatoExportacion { markdown, html, pdf, docx, ods }

class ArchivoExportado {
  const ArchivoExportado(this.nombre, this.tipoMime, this.bytes);
  final String nombre;
  final String tipoMime;
  final Uint8List bytes;
}

/// Por dónde va el recorrido de un documento que lleva dentro el contenido
/// de sus notas incrustadas.
typedef _Compuesto = ({
  PlanIncrustaciones plan,
  ContenidoExportado contenido,
  Map<String, Adjunto> adjuntos,
});

class PluginExportacion extends PluginNotekat {
  const PluginExportacion();

  @override
  String get identificador => 'exportacion';
  @override
  String get nombre => 'Exportación de notas';
  @override
  String get descripcion =>
      'Exporta tus notas a Markdown, HTML, PDF, Word y ODS.';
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

  static String nombreFormato(FormatoExportacion formato) => switch (formato) {
    FormatoExportacion.markdown => 'Markdown',
    FormatoExportacion.docx => 'Word',
    _ => formato.name.toUpperCase(),
  };

  /// Los formatos que pueden llevar dentro el contenido de las notas
  /// incrustadas. Markdown conserva lo escrito y el ODS, también.
  static bool incluyeContenido(FormatoExportacion formato) =>
      formato == FormatoExportacion.html || _llevaImagenes(formato);

  /// Los que guardan las imágenes dentro y pueden prescindir del ZIP.
  static bool _llevaImagenes(FormatoExportacion formato) =>
      formato == FormatoExportacion.pdf || formato == FormatoExportacion.docx;

  /// Si [exportar] entregará un ZIP. Con adjuntos, casi siempre: el
  /// documento los enlaza y viajan a su lado. El PDF y el documento de Word
  /// son la excepción cuando todos son imágenes que ya llevan dentro. Con [incrustadas]
  /// cuentan también los adjuntos del contenido que se incluye.
  bool saleComoZip(
    List<Nota> notas,
    FormatoExportacion formato, {
    List<Adjunto> adjuntos = const [],
    PlanIncrustaciones? incrustadas,
  }) {
    final plan = incluyeContenido(formato) ? incrustadas : null;
    final ids =
        plan?.idsAdjuntos ?? notas.expand((nota) => nota.idsAdjuntos).toSet();
    if (ids.isEmpty) {
      return formato == FormatoExportacion.markdown && notas.length > 1;
    }
    if (!_llevaImagenes(formato)) return true;
    final word = formato == FormatoExportacion.docx;
    final imprimibles = {
      for (final adjunto in adjuntos)
        if (word
            ? MaquetaDocx.esIncrustable(adjunto)
            : MaquetaPdf.esImprimible(adjunto))
          adjunto.id,
    };
    if (!ids.every(imprimibles.contains)) return true;
    final pintados = plan != null
        ? [
            for (final contenido in plan.contenidos)
              if (contenido.idsAdjuntos.isNotEmpty) contenido.nodos,
          ]
        : [
            for (final nota in notas)
              if (nota.idsAdjuntos.isNotEmpty) _analizar(nota.contenido),
          ];
    final incrustables = {
      for (final nodos in pintados)
        ...word
            ? MaquetaDocx.imagenesIncrustables(nodos)
            : MaquetaPdf.imagenesIncrustables(nodos),
    };
    return !ids.every(incrustables.contains);
  }

  /// El formato tal como sale en el menú, con el tipo de archivo que se
  /// obtendrá: «HTML (ZIP con adjuntos)».
  String etiquetaFormato(
    FormatoExportacion formato,
    List<Nota> notas, {
    List<Adjunto> adjuntos = const [],
    PlanIncrustaciones? incrustadas,
  }) {
    final nombre = nombreFormato(formato);
    if (!saleComoZip(
      notas,
      formato,
      adjuntos: adjuntos,
      incrustadas: incrustadas,
    )) {
      return nombre;
    }
    final plan = incluyeContenido(formato) ? incrustadas : null;
    return t(
      plan?.idsAdjuntos.isNotEmpty ??
              notas.any((nota) => nota.idsAdjuntos.isNotEmpty)
          ? '{formato} (ZIP con adjuntos)'
          : '{formato} (ZIP)',
      {'formato': nombre},
    );
  }

  /// Sin [incrustadas], cada `![[Nota]]` sale como un enlace. Con el plan
  /// compuesto para estas mismas [notas], el HTML, el PDF y el documento de
  /// Word llevan dentro lo que el plan dice, y nada más; los demás formatos
  /// no cambian.
  Future<ArchivoExportado> exportar(
    List<Nota> notas,
    FormatoExportacion formato, {
    List<Adjunto> adjuntos = const [],
    AjustesExportacion ajustes = const AjustesExportacion(),
    PlanIncrustaciones? incrustadas,
  }) async {
    if (notas.isEmpty) throw ArgumentError(t('Selecciona al menos una nota.'));
    final plan = incluyeContenido(formato) ? incrustadas : null;
    assert(plan == null || plan.raices.length == notas.length);
    final ids = plan?.idsAdjuntos ?? notas.expand((n) => n.idsAdjuntos).toSet();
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
      final (bytes, incrustados) = await _pdf(notas, ajustes, archivos, plan);
      documento = ArchivoExportado(
        '${_nombreArchivo(notas)}.pdf',
        'application/pdf',
        bytes,
      );
      if (ids.every(incrustados.contains)) return documento;
    } else if (formato == FormatoExportacion.docx) {
      final (bytes, incrustados) = await _docx(notas, ajustes, archivos, plan);
      documento = ArchivoExportado(
        '${_nombreArchivo(notas)}.docx',
        'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
        bytes,
      );
      if (ids.every(incrustados.contains)) return documento;
    } else if (ids.isEmpty) {
      return _documento(notas, formato, ajustes, plan: plan);
    } else if (plan != null) {
      // Los enlaces a los adjuntos se cambian al pintar y no en el texto:
      // así cada encabezado sigue donde el plan lo tiene anotado.
      documento = await _documento(
        notas,
        formato,
        ajustes,
        plan: plan,
        adjuntos: archivos,
      );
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

  /// El documento sin adjuntos aparte: sus enlaces ya son relativos. Con
  /// [plan] los hace relativos aquí, con los [adjuntos] que viajan.
  Future<ArchivoExportado> _documento(
    List<Nota> notas,
    FormatoExportacion formato,
    AjustesExportacion ajustes, {
    PlanIncrustaciones? plan,
    Map<String, Adjunto> adjuntos = const {},
  }) async {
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
        String cuerpo(int indice, Nota nota) => plan == null
            ? _htmlSeguro(_analizar(nota.contenido), anclas, nota: nota.id)
            : _htmlSeguro(
                plan.raices[indice].nodos,
                anclas,
                nota: nota.id,
                en: (
                  plan: plan,
                  contenido: plan.raices[indice],
                  adjuntos: adjuntos,
                ),
              );
        final articulos = [
          for (final (indice, nota) in notas.indexed)
            '<article id="${_escapar(nota.id)}">${ajustes.titulo ? '<h1>${_escapar(nota.titulo)}</h1>' : ''}${ajustes.datos ? '<p class="datos">${_escapar(_datos(nota))}</p>' : ''}${cuerpo(indice, nota)}</article>',
        ];
        final contenido =
            '<!doctype html><html lang="$idioma"><head><meta charset="utf-8">'
            '<meta name="viewport" content="width=device-width,initial-scale=1">'
            '<meta http-equiv="Content-Security-Policy" content="default-src \'none\'; style-src \'unsafe-inline\'; img-src \'self\'${ajustes.imagen == null ? '' : ' data:'}">'
            '<title>${_escapar(nombre)}</title><style>body{font:16px/1.8 system-ui;max-width:850px;margin:48px auto;padding:24px;color:#262330}'
            'h1,h2,h3{line-height:1.3}article{margin-bottom:64px}pre,blockquote{padding:18px;background:#f5f2fa;border-radius:8px}'
            'pre{white-space:pre-wrap}img,.diagrama svg{max-width:100%;height:auto}.diagrama{margin:1em 0;break-inside:avoid}a{color:#7051b8}table{border-collapse:collapse}td,th{border:1px solid #ddd;padding:10px}'
            '.notas-pie{margin-top:32px;padding-top:8px;border-top:1px solid #ddd;font-size:14px}sup a{text-decoration:none}'
            '${plan == null ? '' : _estiloIncrustadas}'
            '${_estiloColores(articulos.join())}'
            '${_estiloMarca(ajustes)}</style></head><body>${_marcaHtml(ajustes)}'
            '${articulos.join()}'
            '</body></html>';
        return ArchivoExportado(
          '$nombre.html',
          'text/html',
          Uint8List.fromList(utf8.encode(contenido)),
        );
      case FormatoExportacion.pdf || FormatoExportacion.docx:
        // [exportar] los compone aparte, con los adjuntos que llevan dentro.
        throw StateError(formato.name);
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

  /// El recuadro de una nota incrustada y el aviso de la que no entra.
  static const _estiloIncrustadas =
      '.incrustada{margin:16px 0;padding:8px 16px;border-left:3px solid #7051b8;background:rgba(112,81,184,.05);border-radius:4px}'
      '.incrustada-titulo{margin:0 0 4px;font-size:13px;font-weight:600;color:#7051b8}'
      '.incrustada-aviso{font-style:italic;color:#6b6573}';

  /// Los del resaltado y los avisos que haya en [cuerpo]; el archivo no lleva
  /// los que no usa.
  static String _estiloColores(String cuerpo) => [
    for (final color in ColorResaltado.values)
      if (cuerpo.contains('<mark class="${color.name}">'))
        'mark.${color.name}{background:#${color.claro}}',
    for (final clase in ClaseAviso.values)
      if (cuerpo.contains('<blockquote class="aviso ${clase.name}">'))
        '.${clase.name}{border-left:4px solid ${_tintaAviso(clase)};background:#f7f6fa}',
  ].join();

  static String _tintaAviso(ClaseAviso clase) => switch (clase) {
    ClaseAviso.nota || ClaseAviso.pendiente => '#1d5fb8',
    ClaseAviso.resumen => '#0b6b64',
    ClaseAviso.consejo => '#14694a',
    ClaseAviso.importante || ClaseAviso.ejemplo => '#7a3fb5',
    ClaseAviso.hecho => '#2f6b3a',
    ClaseAviso.pregunta => '#7f4c00',
    ClaseAviso.atencion => '#a3450b',
    ClaseAviso.peligro => '#b3261e',
    ClaseAviso.cita => '#566579',
  };

  /// Fuera del código, cada salto de línea se ve como en la lectura. Los
  /// enlaces `[[Título]]` a otra nota del archivo llevan a su `<article>`;
  /// [anclas] relaciona cada título, en minúsculas, con el id de su nota.
  /// Las notas al pie de cada [nota] llevan su id delante, para que no se
  /// crucen con las de otra del mismo archivo.
  ///
  /// Con [en], el documento lleva dentro sus notas incrustadas: cada una
  /// sale en su recuadro, los encabezados tienen ancla y los enlaces a una
  /// sección llevan a ella.
  String _htmlSeguro(
    List<md.Node> nodos,
    Map<String, String> anclas, {
    bool codigo = false,
    String nota = '',
    _Compuesto? en,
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
      if (en != null) return _incrustada(nodo, anclas, nota, en);
      return '<p>${_htmlSeguro(nodo.children ?? [], anclas, nota: nota)}</p>';
    }
    if (!permitidas.contains(nodo.tag)) return _escapar(nodo.textContent);
    if (diagramaDe(nodo) case final dibujo?) {
      return '<div class="diagrama">${PinturaDiagrama.svg(dibujo)}</div>';
    }
    if (nodo.tag == 'input') {
      return nodo.attributes.containsKey('checked') ? '[x] ' : '[ ] ';
    }
    if (nodo.tag == 'br' || nodo.tag == 'hr') return '<${nodo.tag}>';
    if (nodo.tag == 'img') {
      final origen = _relativo(nodo.attributes['src'] ?? '', en);
      return _rutaAdjunto(origen)
          ? '<img src="${_escapar(origen)}" alt="${_escapar(nodo.attributes['alt'] ?? '')}">'
          : _escapar(nodo.attributes['alt'] ?? '');
    }
    var atributos = '';
    if (nodo.tag == 'mark') {
      final color = ColorResaltado.deClase(nodo.attributes['class']);
      if (color != null) atributos = ' class="${color.name}"';
    }
    if (nodo.tag == 'blockquote') {
      final clase = ClaseAviso.values
          .asNameMap()[nodo.attributes[CitaOAviso.atributo]];
      if (clase != null) atributos = ' class="aviso ${clase.name}"';
    }
    if (en?.contenido.anclaTitulo(nodo) case final ancla?) {
      atributos = ' id="${_escapar(ancla)}"';
    }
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
      final enlace = _relativo(nodo.attributes['href'] ?? '', en);
      final uri = Uri.tryParse(enlace);
      final interno = !enlace.startsWith('notekat:')
          ? null
          : en == null
          ? anclaInterna(anclas, enlace)
          : en.plan.ancla(destinoInterno(enlace), en.contenido);
      if (interno != null) {
        atributos = ' href="#${_escapar(Uri.encodeComponent(interno))}"';
      } else if (uri != null &&
          ({'http', 'https', 'mailto'}.contains(uri.scheme) ||
              _rutaAdjunto(enlace))) {
        atributos = ' href="${_escapar(enlace)}" rel="noopener noreferrer"';
      }
    }
    return '<${nodo.tag}$atributos>${_htmlSeguro(nodo.children ?? [], anclas, codigo: codigo || nodo.tag == 'pre', nota: nota, en: en)}</${nodo.tag}>';
  }).join();

  /// Con el contenido incluido, el enlace a un adjunto se hace relativo aquí
  /// y no en el texto de la nota.
  String _relativo(String ruta, _Compuesto? en) =>
      en != null && ruta.startsWith('adjunto:')
      ? en.adjuntos[Adjunto.idDeEnlace(ruta)]?.enlaceExportado ?? ruta
      : ruta;

  /// `![[Nota]]` con el contenido incluido: la nota, o su sección, en un
  /// recuadro con su título. La que no entra queda como su enlace y el
  /// porqué; la que ya está más arriba, como un enlace que vuelve a ella.
  String _incrustada(
    md.Element nodo,
    Map<String, String> anclas,
    String nota,
    _Compuesto en,
  ) {
    final enlace = _htmlSeguro(nodo.children ?? [], anclas, nota: nota, en: en);
    final incrustacion = en.plan.de(nodo);
    if (incrustacion == null) return '<p>$enlace</p>';
    final dentro = incrustacion.contenido;
    if (dentro == null) {
      final vuelta = incrustacion.ancla;
      return '<p class="incrustada-aviso">'
          '${vuelta == null ? enlace : '<a href="#${_escapar(Uri.encodeComponent(vuelta))}">${_escapar(nodo.textContent)}</a>'}'
          ' · ${_escapar(incrustacion.aviso ?? '')}</p>';
    }
    return '<section class="incrustada" id="${_escapar(dentro.ancla)}">'
        '<p class="incrustada-titulo">${_escapar(incrustacion.titulo)}</p>'
        '${dentro.vacio ? '<p class="incrustada-aviso">${_escapar(t('La nota está vacía.'))}</p>' : _htmlSeguro(dentro.nodos, anclas, nota: dentro.ancla, en: (plan: en.plan, contenido: dentro, adjuntos: en.adjuntos))}'
        '</section>';
  }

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

  /// El documento de Word y los adjuntos que lleva dentro como imagen.
  Future<(Uint8List, Set<String>)> _docx(
    List<Nota> notas,
    AjustesExportacion ajustes,
    Map<String, Adjunto> adjuntos,
    PlanIncrustaciones? plan,
  ) async {
    final maqueta = MaquetaDocx(
      ajustes: ajustes,
      adjuntos: adjuntos,
      anclas: indiceTitulos(
        notas.map((nota) => (id: nota.id, titulo: nota.titulo)),
      ),
      plan: plan,
    );
    final contenidos = [
      for (final (indice, nota) in notas.indexed)
        (
          id: nota.id,
          titulo: ajustes.titulo ? nota.titulo : null,
          datos: ajustes.datos ? _datos(nota) : null,
          nodos: plan?.raices[indice].nodos ?? _analizar(nota.contenido),
          contenido: plan?.raices[indice],
        ),
    ];
    // Word no dibuja SVG en todas sus versiones: los diagramas van en PNG.
    await maqueta.prepararDiagramas([
      for (final contenido in contenidos) ...contenido.nodos,
      for (final incrustacion in plan?.incrustaciones ?? const <Incrustacion>[])
        ...?incrustacion.contenido?.nodos,
    ]);
    final bytes = maqueta.componer(
      contenidos,
      titulo: notas.length == 1 ? notas.first.titulo : 'Notekat',
      fecha: notas
          .map((nota) => nota.modificadaEl)
          .reduce((a, b) => a.isAfter(b) ? a : b),
    );
    return (bytes, maqueta.incrustados);
  }

  /// El PDF y los adjuntos que lleva dentro como imagen.
  Future<(Uint8List, Set<String>)> _pdf(
    List<Nota> notas,
    AjustesExportacion ajustes,
    Map<String, Adjunto> adjuntos,
    PlanIncrustaciones? plan,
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
      plan: plan,
    );
    final bytes = ajustes.imagen;
    final imagen = bytes == null ? null : pdf.MemoryImage(bytes);
    for (final (indice, nota) in notas.indexed) {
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
            if (plan == null)
              ...maqueta.bloques(_analizar(nota.contenido))
            else
              ...maqueta.contenido(plan.raices[indice]),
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
    final constructor = XmlNodeBuilder();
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
