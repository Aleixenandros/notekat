// ignore_for_file: deprecated_member_use
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/aplicacion_notekat.dart';
import 'package:notekat/dominio/adjunto.dart';
import 'package:notekat/dominio/boveda.dart';
import 'package:notekat/dominio/espacio.dart';
import 'package:notekat/dominio/formatos_markdown.dart';
import 'package:notekat/dominio/nota.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';
import 'package:notekat/interfaz/componentes/dialogo_incrustadas.dart';
import 'package:notekat/plugins/exportacion_pdf.dart';
import 'package:notekat/plugins/incrustaciones_exportacion.dart';
import 'package:notekat/plugins/plugin_exportacion.dart';
import 'package:pdf/widgets.dart' as pdf;

import 'soporte/repositorio_memoria.dart';
import 'soporte/selector_archivos_memoria.dart';

const plugin = PluginExportacion();

Nota nota(
  String id,
  String titulo,
  String contenido, {
  String espacio = '',
  bool eliminada = false,
}) => Nota(
  id: id,
  titulo: titulo,
  contenido: contenido,
  creadaEl: DateTime(2026),
  modificadaEl: DateTime(2026),
  espacio: espacio,
  eliminada: eliminada,
);

/// Como la bóveda: por título, en el mismo espacio y fuera de la papelera.
BuscadorNota entre(List<Nota> notas) =>
    (titulo, espacio) => notas
        .where(
          (nota) =>
              !nota.eliminada &&
              nota.espacio == espacio &&
              nota.titulo.toLowerCase() == titulo.trim().toLowerCase(),
        )
        .firstOrNull;

/// El plan de exportar [elegidas] con el contenido incluido, en una bóveda
/// con [todas].
PlanIncrustaciones plan(List<Nota> elegidas, List<Nota> todas) =>
    PlanIncrustaciones.componer(elegidas, entre(todas));

Future<String> html(
  List<Nota> notas, {
  PlanIncrustaciones? incrustadas,
  List<Adjunto> adjuntos = const [],
}) async {
  final archivo = await plugin.exportar(
    notas,
    FormatoExportacion.html,
    incrustadas: incrustadas,
    adjuntos: adjuntos,
  );
  if (archivo.tipoMime == 'text/html') return utf8.decode(archivo.bytes);
  final zip = ZipDecoder().decodeBytes(archivo.bytes, verify: true);
  return utf8.decode(
    zip.files.singleWhere((f) => f.name.endsWith('.html')).content,
  );
}

Future<Uint8List> pdfDe(
  List<Nota> notas, {
  PlanIncrustaciones? incrustadas,
}) async => (await plugin.exportar(
  notas,
  FormatoExportacion.pdf,
  incrustadas: incrustadas,
)).bytes;

/// El PDF tal cual y con sus flujos descomprimidos, para buscar en él.
String legible(Uint8List bytes) {
  final crudo = latin1.decode(bytes);
  final partes = [crudo];
  for (final flujo in RegExp(
    r'stream\r?\n',
  ).allMatches(crudo).map((m) => m.end)) {
    final fin = crudo.indexOf('endstream', flujo);
    if (fin < 0) continue;
    try {
      partes.add(
        latin1.decode(
          const ZLibDecoder().decodeBytes(bytes.sublist(flujo, fin)),
        ),
      );
    } catch (_) {
      // Flujos sin comprimir o que no son zlib.
    }
  }
  return partes.join('\n');
}

int imagenes(Uint8List pdf) =>
    RegExp(r'/Subtype\s*/Image').allMatches(latin1.decode(pdf)).length;

/// El texto de un PDF no se puede buscar en sus bytes: va con la numeración
/// de la fuente. Se lee de lo que se maqueta, que es lo que después se
/// pinta. Cada ancla sale como `{#nombre}` y cada enlace interno, como
/// `{→destino}` tras su texto.
String textoMaquetado(Iterable<pdf.Widget> widgets) {
  String tramo(pdf.InlineSpan parte) {
    final destino = switch (parte.annotation) {
      pdf.AnnotationLink(:final destination) => '{→$destination}',
      _ => '',
    };
    return switch (parte) {
      pdf.TextSpan(:final text, :final children) =>
        '${text ?? ''}${children?.map(tramo).join() ?? ''}$destino',
      pdf.WidgetSpan(:final child) => '${textoMaquetado([child])}$destino',
      _ => '',
    };
  }

  String uno(pdf.Widget widget) => switch (widget) {
    pdf.RichText(:final text) => tramo(text),
    PalabraSintetica(:final texto) => texto,
    pdf.Anchor(:final name, :final child) =>
      '{#$name}${child == null ? '' : uno(child)}',
    pdf.Header(:final child) => child == null ? '' : uno(child),
    pdf.Container(:final child) => child == null ? '' : uno(child),
    pdf.SingleChildWidget(:final child) => child == null ? '' : uno(child),
    pdf.Flex(:final children) => children.map(uno).join(' '),
    _ => '',
  };

  return widgets.map(uno).where((texto) => texto.isNotEmpty).join('\n');
}

/// Lo que se maqueta en el PDF de [notas]: con [incrustadas], el contenido
/// incluido; sin él, como siempre.
Future<String> textoPdf(
  List<Nota> notas, {
  PlanIncrustaciones? incrustadas,
}) async {
  final fuentes = await FuentesPdf.obtener();
  final maqueta = MaquetaPdf(
    fuentes: fuentes,
    texto: fuentes.texto,
    mono: fuentes.mono,
    adjuntos: const {},
    anclas: const {},
    altoImagen: 500,
    plan: incrustadas,
  );
  return textoMaquetado([
    if (incrustadas == null)
      for (final nota in notas)
        ...maqueta.bloques(FormatosMarkdown.analizar(nota.contenido))
    else
      for (final raiz in incrustadas.raices) ...maqueta.contenido(raiz),
  ]);
}

/// Cuántas veces está [parte] en [texto].
int veces(String texto, String parte) => parte.allMatches(texto).length;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GestorIdiomas.instancia.cargar());
  setUp(() => GestorIdiomas.instancia.actual = 'es');

  group('Por defecto', () {
    final a = nota('a', 'A', 'Antes\n\n![[B]]\n\n## Sección\n\nDespués');
    final b = nota('b', 'B', 'Contenido de B');

    test('La nota incrustada sale como un enlace, igual que antes', () async {
      final antes = await html([a]);
      expect(antes, contains('<p>Antes</p><p><a>B</a></p>'));
      expect(antes, contains('<h2>Sección</h2>'));
      expect(antes, isNot(contains('Contenido de B')));
      expect(antes, isNot(contains('incrustada')));

      // Componer el plan para la vista previa no cambia lo que sale si
      // después no se pide incluir el contenido.
      plan([a], [a, b]);
      expect(await html([a]), antes);

      final texto = await textoPdf([a]);
      expect(texto, contains('Antes\nB\n'));
      expect(texto, isNot(contains('Contenido de B')));
      expect(legible(await pdfDe([a])), isNot(contains('nota-b')));
    });

    test('Markdown y ODS no cambian aunque se pida el contenido', () async {
      final incrustadas = plan([a], [a, b]);
      final markdown = await plugin.exportar(
        [a],
        FormatoExportacion.markdown,
        incrustadas: incrustadas,
      );
      expect(utf8.decode(markdown.bytes), a.contenido);
      String hoja(ArchivoExportado ods) => utf8.decode(
        ZipDecoder().decodeBytes(ods.bytes).findFile('content.xml')!.content,
      );
      final sin = await plugin.exportar([a], FormatoExportacion.ods);
      final con = await plugin.exportar(
        [a],
        FormatoExportacion.ods,
        incrustadas: incrustadas,
      );
      expect(hoja(con), hoja(sin));
      expect(hoja(con), isNot(contains('Contenido de B')));
      expect(PluginExportacion.incluyeContenido(FormatoExportacion.ods), false);
      expect(
        PluginExportacion.incluyeContenido(FormatoExportacion.markdown),
        false,
      );
    });
  });

  group('Con «Incluir contenido»', () {
    test('El HTML lleva el texto de la incrustada, en su sitio, delimitado '
        'y con su título', () async {
      final a = nota('a', 'A', 'Antes\n\n![[B]]\n\nDespués');
      final b = nota('b', 'B', 'Contenido de **B**');
      final incrustadas = plan([a], [a, b]);
      expect(incrustadas.incluidas.single.nota, b);
      expect(incrustadas.incluidas.single.seccion, isNull);
      expect(incrustadas.avisos, isEmpty);

      final salida = await html([a], incrustadas: incrustadas);
      expect(
        salida,
        contains(
          '<p>Antes</p>'
          '<section class="incrustada" id="b.i1">'
          '<p class="incrustada-titulo">B</p>'
          '<p>Contenido de <strong>B</strong></p>'
          '</section>'
          '<p>Después</p>',
        ),
      );
      expect(salida, contains('.incrustada{'));
    });

    test('El PDF lleva el texto de la incrustada, con su título y su '
        'ancla', () async {
      final a = nota('a', 'A', 'Antes\n\n![[B]]\n\nDespués');
      final b = nota('b', 'B', 'Contenido de B');
      final incrustadas = plan([a], [a, b]);
      expect(
        await textoPdf([a], incrustadas: incrustadas),
        'Antes\n{#nota-b.i1}B\nContenido de B\nDespués',
      );
      final bytes = await pdfDe([a], incrustadas: incrustadas);
      expect(ascii.decode(bytes.take(5).toList()), '%PDF-');
      expect(legible(bytes), contains('(nota-b.i1)<</D['));
    });

    test('Una incrustada larga pasa de página en el PDF', () async {
      final b = nota(
        'b',
        'B',
        '${List.generate(140, (i) => 'Párrafo $i de la incrustada.').join('\n\n')}'
            '\n\n| N | Valor |\n|---|---|\n'
            '${List.generate(90, (i) => '| $i | fila |').join('\n')}',
      );
      final a = nota('a', 'A', 'Antes\n\n![[B]]\n\nDespués');
      int paginas(Uint8List pdf) =>
          RegExp(r'/Type\s*/Page\b').allMatches(latin1.decode(pdf)).length;
      final corto = await pdfDe([a]);
      final largo = await pdfDe([a], incrustadas: plan([a], [a, b]));
      expect(paginas(corto), 1);
      expect(paginas(largo), greaterThan(3));
    });

    test('También entra la que está en una lista o en una cita', () async {
      final a = nota('a', 'A', '- Punto\n  ![[B]]\n\n> Cita\n> ![[C]]');
      final b = nota('b', 'B', 'Contenido de B');
      final c = nota('c', 'C', 'Contenido de C');
      final incrustadas = plan([a], [a, b, c]);
      expect(incrustadas.incluidas.map((i) => i.nota!.id), ['b', 'c']);
      final salida = await html([a], incrustadas: incrustadas);
      expect(
        salida,
        contains(
          '<li>Punto<section class="incrustada" id="b.i1">'
          '<p class="incrustada-titulo">B</p><p>Contenido de B</p>'
          '</section></li>',
        ),
      );
      expect(salida, contains('<p>Contenido de C</p></section></blockquote>'));
      final texto = await textoPdf([a], incrustadas: incrustadas);
      expect(texto, contains('Punto\n{#nota-b.i1}B\nContenido de B'));
      expect(texto, contains('{#nota-c.i2}C\nContenido de C'));
      // Sin el contenido, la lista sigue como estaba: el enlace en su línea.
      expect(await textoPdf([a]), contains('PuntoB'));
    });

    test('![[Nota#Sección]] incluye solo esa sección, hasta el siguiente '
        'encabezado de igual o mayor nivel', () async {
      final b = nota(
        'b',
        'B',
        'Intro\n\n'
            '## Uno\n\nTexto uno\n\n### Detalle\n\nTexto detalle\n\n'
            '## Dos\n\nTexto dos\n\n'
            'Tema\n----\n\nTexto tema\n\n'
            '# Fin\n\nTexto fin',
      );
      final a = nota('a', 'A', '![[B#uno]]\n\n![[B#Tema]]');
      final incrustadas = plan([a], [a, b]);
      expect(incrustadas.incluidas.map((i) => i.seccion), ['uno', 'Tema']);
      expect(incrustadas.incluidas.map((i) => i.titulo), [
        'B › uno',
        'B › Tema',
      ]);

      for (final salida in [
        await html([a], incrustadas: incrustadas),
        await textoPdf([a], incrustadas: incrustadas),
      ]) {
        for (final dentro in ['Texto uno', 'Texto detalle', 'Texto tema']) {
          expect(salida, contains(dentro));
        }
        for (final fuera in ['Intro', 'Texto dos', 'Texto fin']) {
          expect(salida, isNot(contains(fuera)), reason: fuera);
        }
        expect(salida, contains('B › uno'));
      }
    });

    test('Los enlaces a una sección saltan a su encabezado dentro del '
        'archivo', () async {
      final b = nota(
        'b',
        'B',
        'Intro\n\n## Uno\n\nTexto\n\n### Detalle\n\nMás\n\n## Dos\n\nFin',
      );
      final a = nota(
        'a',
        'A',
        'Ver [[B#Detalle]], [[B#Dos]], [[B]] y [[#Propia]].\n\n'
            '![[B#Uno]]\n\n## Propia\n\nFin',
      );
      final detalle = b.contenido.indexOf('### Detalle');
      final dos = b.contenido.indexOf('## Dos');
      final propia = a.contenido.indexOf('## Propia');

      var incrustadas = plan([a], [a, b]);
      var salida = await html([a], incrustadas: incrustadas);
      // La sección está dentro del recuadro: el enlace lleva a su encabezado.
      expect(salida, contains('<a href="#b.i1.s$detalle">B#Detalle</a>'));
      expect(salida, contains('<h3 id="b.i1.s$detalle">Detalle</h3>'));
      // «Dos» y la nota entera no están en el archivo.
      expect(salida, contains('<a>B#Dos</a>'));
      expect(salida, contains('<a>B</a>'));
      expect(salida, contains('<a href="#a.s$propia">#Propia</a>'));
      expect(salida, contains('<h2 id="a.s$propia">Propia</h2>'));

      final texto = await textoPdf([a], incrustadas: incrustadas);
      expect(texto, contains('B#Detalle{→nota-b.i1.s$detalle}'));
      expect(texto, contains('{#nota-b.i1.s$detalle}Detalle'));
      expect(texto, contains('#Propia{→nota-a.s$propia}'));
      expect(texto, contains(', B#Dos, B y '));
      final bytes = legible(await pdfDe([a], incrustadas: incrustadas));
      expect(bytes, contains('/S/GoTo/D(nota-b.i1.s$detalle)'));
      expect(bytes, contains('(nota-b.i1.s$detalle)<</D['));

      // Con B también elegida, lo que no está en el recuadro lleva a ella.
      incrustadas = plan([a, b], [a, b]);
      salida = await html([a, b], incrustadas: incrustadas);
      expect(salida, contains('<a href="#b.s$dos">B#Dos</a>'));
      expect(salida, contains('<a href="#b">B</a>'));
      expect(salida, contains('<h2 id="b.s$dos">Dos</h2>'));
      expect(salida, contains('<article id="b">'));
    });

    test(
      'A → B → A no se repite: la segunda A es un enlace de retorno',
      () async {
        final a = nota('a', 'A', 'Soy A\n\n![[B]]');
        final b = nota('b', 'B', 'Soy B\n\n![[A|vuelta]]');
        final incrustadas = plan([a], [a, b]);
        expect(incrustadas.incrustaciones.map((i) => i.estado), [
          EstadoIncrustacion.incluida,
          EstadoIncrustacion.retorno,
        ]);
        expect(incrustadas.incluidas.map((i) => i.nota!.id), ['b']);
        expect(incrustadas.avisos.single.ancla, 'a');

        final salida = await html([a], incrustadas: incrustadas);
        expect(veces(salida, 'Soy A'), 1);
        expect(veces(salida, 'Soy B'), 1);
        expect(
          salida,
          contains(
            '<p class="incrustada-aviso"><a href="#a">vuelta</a>'
            ' · Ya se muestra más arriba.</p>',
          ),
        );
        expect(salida, contains('<article id="a">'));

        final texto = await textoPdf([a], incrustadas: incrustadas);
        expect(veces(texto, 'Soy A'), 1);
        expect(texto, contains('vuelta{→nota-a} · Ya se muestra más arriba.'));
        expect(
          legible(await pdfDe([a], incrustadas: incrustadas)),
          contains('/S/GoTo/D(nota-a)'),
        );
      },
    );

    test('El retorno lleva a donde la nota ya está, también dentro de '
        'otra, y una nota no se incluye en sí misma', () async {
      final x = nota('x', 'X', '![[A]]');
      final a = nota('a', 'A', 'Soy A\n\n![[B]]\n\n![[A]]\n\n## Parte\n\nP');
      final b = nota('b', 'B', 'Soy B\n\n![[A]]\n\n![[A#Parte]]');
      final parte = a.contenido.indexOf('## Parte');
      final incrustadas = plan([x], [x, a, b]);
      expect(
        incrustadas.incrustaciones.map((i) => (i.destino, i.estado, i.ancla)),
        [
          ('A', EstadoIncrustacion.incluida, null),
          ('B', EstadoIncrustacion.incluida, null),
          // Dentro de B, A ya está más arriba, incrustada en X.
          ('A', EstadoIncrustacion.retorno, 'a.i1'),
          ('A#Parte', EstadoIncrustacion.retorno, 'a.i1.s$parte'),
          // A dentro de A.
          ('A', EstadoIncrustacion.retorno, 'a.i1'),
        ],
      );
      final salida = await html([x], incrustadas: incrustadas);
      expect(veces(salida, 'Soy A'), 1);
      expect(salida, contains('<a href="#a.i1.s$parte">A#Parte</a>'));
      expect(salida, contains('<h2 id="a.i1.s$parte">Parte</h2>'));

      // Una sección propia sí se incluye, pero no dentro de sí misma.
      final sola = nota(
        's',
        'Sola',
        '![[#Parte]]\n\n## Parte\n\nTexto\n\n![[Sola#Parte]]\n\n## Otra',
      );
      final parteSola = sola.contenido.indexOf('## Parte');
      final propia = plan([sola], [sola]);
      expect(propia.incrustaciones.map((i) => (i.estado, i.ancla)), [
        (EstadoIncrustacion.incluida, null),
        (EstadoIncrustacion.retorno, 's.i1'),
        // La que está escrita en la propia sección, vista desde la nota.
        (EstadoIncrustacion.incluida, null),
        (EstadoIncrustacion.retorno, 's.i2'),
      ]);
      expect(propia.incluidas.single.contenido!.ancla, 's.i1');
      final entera = await html([sola], incrustadas: propia);
      expect(veces(entera, 'Texto'), 3);
      // Cada aparición de la sección tiene su propia ancla.
      for (final ancla in ['s', 's.i1', 's.i2']) {
        expect(entera, contains('id="$ancla.s$parteSola">Parte</h2>'));
      }
    });

    test('Hay un tope de profundidad y otro de notas incluidas', () async {
      final cadena = [
        for (var i = 1; i <= 6; i++)
          nota('n$i', 'N$i', 'Texto $i\n\n![[N${i + 1}]]'),
      ];
      final profundo = plan([cadena.first], cadena);
      expect(profundo.incluidas.map((i) => i.nota!.id), ['n2', 'n3', 'n4']);
      expect(profundo.avisos.single.estado, EstadoIncrustacion.excedida);
      final salida = await html([cadena.first], incrustadas: profundo);
      expect(salida, contains('Texto 4'));
      expect(salida, isNot(contains('Texto 5')));
      expect(
        salida,
        contains(
          '<a>N5</a> · Hay demasiadas notas incrustadas una dentro de otra.',
        ),
      );

      final muchas = [
        for (var i = 0; i < PlanIncrustaciones.maximoIncluidas + 5; i++)
          nota('m$i', 'M$i', 'Suelta $i'),
      ];
      final indice = nota(
        'i',
        'Índice',
        muchas.map((n) => '![[${n.titulo}]]').join('\n\n'),
      );
      final ancho = plan([indice], [indice, ...muchas]);
      expect(ancho.incluidas, hasLength(PlanIncrustaciones.maximoIncluidas));
      expect(ancho.avisos, hasLength(5));
    });

    test('Una nota o una sección que falta queda como enlace con su aviso, '
        'sin romper la exportación', () async {
      final a = nota(
        'a',
        'A',
        'Antes\n\n![[Falta]]\n\n![[B#Nada]]\n\n> ![[Otra#x]]\n\nDespués',
      );
      final b = nota('b', 'B', '## Algo\n\nTexto de B');
      final incrustadas = plan([a], [a, b]);
      expect(incrustadas.incluidas, isEmpty);
      expect(incrustadas.avisos.map((i) => (i.estado, i.aviso)), [
        (EstadoIncrustacion.sinNota, '«Falta» no existe todavía.'),
        (EstadoIncrustacion.sinSeccion, '«B» no tiene ninguna sección «Nada».'),
        (EstadoIncrustacion.sinNota, '«Otra» no existe todavía.'),
      ]);

      final salida = await html([a], incrustadas: incrustadas);
      expect(
        salida,
        contains(
          '<p class="incrustada-aviso"><a>Falta</a>'
          ' · «Falta» no existe todavía.</p>',
        ),
      );
      expect(
        salida,
        contains('<a>B#Nada</a> · «B» no tiene ninguna sección «Nada».'),
      );
      expect(salida, contains('<p>Después</p>'));
      expect(salida, isNot(contains('Texto de B')));

      final texto = await textoPdf([a], incrustadas: incrustadas);
      expect(texto, contains('Falta · «Falta» no existe todavía.'));
      expect(texto, contains('B#Nada · «B» no tiene ninguna sección «Nada».'));
      expect(texto, contains('Después'));
      final bytes = await pdfDe([a], incrustadas: incrustadas);
      expect(ascii.decode(bytes.take(5).toList()), '%PDF-');

      // Una nota vacía entra, y lo dice.
      final vacia = nota('v', 'Vacía', '  \n');
      final c = nota('c', 'C', '![[Vacía]]');
      final conVacia = plan([c], [c, vacia]);
      expect(conVacia.avisos, isEmpty);
      expect(
        await html([c], incrustadas: conVacia),
        contains(
          '<p class="incrustada-titulo">Vacía</p>'
          '<p class="incrustada-aviso">La nota está vacía.</p>',
        ),
      );
      expect(
        await textoPdf([c], incrustadas: conVacia),
        contains('La nota está vacía.'),
      );
    });

    test('Dos notas con el mismo identificador de pie conservan cada una '
        'su nota al pie y sus saltos', () async {
      final a = nota(
        'a',
        'A',
        'Texto A[^1].\n\n![[B]]\n\nFinal de A.\n\n[^1]: Pie de A.',
      );
      final b = nota(
        'b',
        'B',
        'Texto B[^1] y otra vez[^1].\n\n[^1]: Pie de B.',
      );
      final c = nota('c', 'C', 'Texto C.\n\n![[B]]');
      final incrustadas = plan([a, c], [a, b, c]);
      final salida = await html([a, c], incrustadas: incrustadas);

      // La llamada y la nota de A, con su ida y su vuelta.
      expect(
        salida,
        contains('Texto A<sup><a href="#a-fn-1" id="a-fnref-1">1</a></sup>'),
      );
      expect(
        salida,
        contains(
          '<li id="a-fn-1"><p>Pie de A. <a href="#a-fnref-1">↩</a></p></li>',
        ),
      );
      // Las de B, dentro de su recuadro y con el nombre de esa aparición.
      expect(
        salida,
        contains(
          'Texto B<sup><a href="#b.i1-fn-1" id="b.i1-fnref-1">1</a></sup>',
        ),
      );
      expect(
        salida,
        contains(
          '<li id="b.i1-fn-1"><p>Pie de B. <a href="#b.i1-fnref-1">↩</a>'
          ' <a href="#b.i1-fnref-1-2">↩<sup>2</sup></a></p></li>',
        ),
      );
      expect(salida, contains('id="b.i1-fnref-1-2"'));
      final recuadro = salida.indexOf('<section class="incrustada" id="b.i1">');
      final pieB = salida.indexOf('Pie de B.');
      final finalA = salida.indexOf('Final de A.');
      final pieA = salida.indexOf('Pie de A.');
      expect(recuadro, lessThan(pieB));
      expect(pieB, lessThan(finalA), reason: 'la lista de B va en su recuadro');
      expect(finalA, lessThan(pieA));
      // B otra vez, incrustada en C: otra aparición, otros nombres.
      expect(salida, contains('<li id="b.i2-fn-1">'));

      // Ningún identificador se repite y todo salto tiene adónde ir.
      final ids = RegExp(r' id="([^"]+)"')
          .allMatches(salida)
          .map((m) => m[1]!)
          .toList();
      expect(ids.toSet(), hasLength(ids.length));
      for (final salto in RegExp(r' href="#([^"]+)"').allMatches(salida)) {
        expect(ids, contains(salto[1]), reason: salto[0]);
      }

      final texto = await textoPdf([a, c], incrustadas: incrustadas);
      expect(veces(texto, 'Pie de B.'), 2);
      expect(veces(texto, 'Pie de A.'), 1);
      expect(
        texto.indexOf('Pie de B.'),
        lessThan(texto.indexOf('Final de A.')),
      );
      expect(
        ascii.decode(
          (await pdfDe([a, c], incrustadas: incrustadas)).take(5).toList(),
        ),
        '%PDF-',
      );
    });

    test('Una sección se lleva las notas al pie que llama, aunque estén '
        'definidas fuera de ella', () async {
      final b = nota(
        'b',
        'B',
        '## Uno\n\nDato[^n].\n\n## Dos\n\nOtro[^m].\n\n'
            '[^n]: Pie n,\n    en dos líneas.\n[^m]: Pie m.\n',
      );
      expect(
        FormatosMarkdown.definicionesPie(b.contenido)
            .map((d) => b.contenido.substring(d.inicio, d.fin)),
        ['[^n]: Pie n,\n    en dos líneas.\n', '[^m]: Pie m.\n'],
      );
      final a = nota('a', 'A', 'Propia[^n].\n\n![[B#Uno]]\n\n[^n]: Pie de A.');
      final incrustadas = plan([a], [a, b]);
      final salida = await html([a], incrustadas: incrustadas);
      expect(
        salida,
        contains('Dato<sup><a href="#b.i1-fn-n" id="b.i1-fnref-n">1</a></sup>'),
      );
      expect(
        salida,
        contains('<li id="b.i1-fn-n"><p>Pie n,<br>en dos líneas.'),
      );
      expect(salida, contains('<li id="a-fn-n"><p>Pie de A.'));
      expect(salida, isNot(contains('Pie m.')));
      expect(salida, isNot(contains('Otro')));
      // El encabezado de la sección sigue en su sitio para los enlaces.
      expect(salida, contains('<h2 id="b.i1.s0">Uno</h2>'));
    });

    test('Los adjuntos de la incrustada se cuentan en la vista previa y '
        'viajan como en cada formato', () async {
      final png = Adjunto.crear('foto.png', await _png(12, 8));
      final informe = Adjunto.crear('informe.pdf', utf8.encode('%PDF-1.7\nx'));
      final propio = Adjunto.crear('propio.png', await _png(6, 6));
      final b = nota(
        'b',
        'B',
        '## Uno\n\n${png.markdown}\n\n## Dos\n\n[el informe](${informe.enlace})',
      );
      final a = nota('a', 'A', '${propio.markdown}\n\n![[B]]');
      final adjuntos = [png, informe, propio];
      final incrustadas = plan([a], [a, b]);
      // El de A ya viajaba: los que arrastra B son los otros dos.
      expect(incrustadas.adjuntosArrastrados, {png.id, informe.id});
      expect(incrustadas.idsAdjuntos, {png.id, informe.id, propio.id});

      final zip = ZipDecoder().decodeBytes(
        (await plugin.exportar(
          [a],
          FormatoExportacion.html,
          adjuntos: adjuntos,
          incrustadas: incrustadas,
        )).bytes,
        verify: true,
      );
      for (final adjunto in adjuntos) {
        expect(zip.findFile(adjunto.rutaExportada)!.content, adjunto.bytes);
      }
      final salida = utf8.decode(zip.findFile('A.html')!.content);
      String ruta(Adjunto adjunto) =>
          const HtmlEscape().convert(adjunto.enlaceExportado);
      expect(salida, contains('<img src="${ruta(png)}" alt="foto.png">'));
      expect(
        salida,
        contains(
          '<a href="${ruta(informe)}" rel="noopener noreferrer">'
          'el informe</a>',
        ),
      );
      final imagenPropia = '<img src="${ruta(propio)}" alt="propio.png">';
      expect(salida, contains(imagenPropia));
      // Sin incluir el contenido, solo viaja el de A.
      final siempre = ZipDecoder().decodeBytes(
        (await plugin.exportar(
          [a],
          FormatoExportacion.html,
          adjuntos: adjuntos,
        )).bytes,
      );
      expect(siempre.findFile(png.rutaExportada), isNull);
      expect(siempre.findFile(propio.rutaExportada), isNotNull);
      // Y su imagen se enlaza igual de las dos maneras.
      expect(
        utf8.decode(siempre.findFile('A.html')!.content),
        contains(imagenPropia),
      );

      // El PDF lleva dentro las imágenes y el informe viaja a su lado.
      final conInforme = await plugin.exportar(
        [a],
        FormatoExportacion.pdf,
        adjuntos: adjuntos,
        incrustadas: incrustadas,
      );
      expect(conInforme.tipoMime, 'application/zip');
      final paquete = ZipDecoder().decodeBytes(conInforme.bytes, verify: true);
      expect(
        imagenes(paquete.findFile('A.pdf')!.content),
        greaterThanOrEqualTo(2),
      );
      expect(paquete.findFile(informe.rutaExportada), isNotNull);

      // Solo la sección pedida: el informe, que está en la otra, no entra.
      final c = nota('c', 'C', '![[B#Uno]]');
      final seccion = plan([c], [b, c]);
      expect(seccion.adjuntosArrastrados, {png.id});
      final soloPdf = await plugin.exportar(
        [c],
        FormatoExportacion.pdf,
        adjuntos: adjuntos,
        incrustadas: seccion,
      );
      expect(soloPdf.tipoMime, 'application/pdf');
      expect(imagenes(soloPdf.bytes), greaterThanOrEqualTo(1));

      // La etiqueta y lo que sale coinciden, con el contenido y sin él.
      for (final (notas, conContenido) in [
        ([a], incrustadas),
        ([c], seccion),
        ([c], null),
      ]) {
        for (final formato in FormatoExportacion.values) {
          final archivo = await plugin.exportar(
            notas,
            formato,
            adjuntos: adjuntos,
            incrustadas: conContenido,
          );
          expect(
            archivo.tipoMime == 'application/zip',
            plugin.saleComoZip(
              notas,
              formato,
              adjuntos: adjuntos,
              incrustadas: conContenido,
            ),
            reason: '$formato con ${notas.map((n) => n.id)}',
          );
        }
      }
      expect(
        plugin.etiquetaFormato(FormatoExportacion.html, [
          c,
        ], adjuntos: adjuntos),
        'HTML',
      );
      expect(
        plugin.etiquetaFormato(
          FormatoExportacion.html,
          [c],
          adjuntos: adjuntos,
          incrustadas: seccion,
        ),
        'HTML (ZIP con adjuntos)',
      );

      // Si falta un adjunto de la incrustada, se dice en vez de exportar
      // un documento cojo.
      await expectLater(
        plugin.exportar(
          [c],
          FormatoExportacion.html,
          adjuntos: [informe],
          incrustadas: seccion,
        ),
        throwsFormatException,
      );
    });

    test('No entra contenido de otro espacio ni de la papelera', () async {
      final a = nota(
        'a',
        'A',
        'Soy A\n\n![[Borrada]]\n\n![[Ajena]]\n\n![[Mía]]',
      );
      final borrada = nota('x', 'Borrada', 'En la papelera', eliminada: true);
      final ajena = nota('y', 'Ajena', 'De otro espacio', espacio: 't');
      final mia = nota('z', 'Mía', 'Del mismo espacio\n\n![[Ajena]]');
      final notas = [a, borrada, ajena, mia];
      final c = ControladorBoveda(
        RepositorioMemoria()
          ..guardada = Boveda(
            notas: notas,
            espacios: const [Espacio(id: 't', nombre: 'Trabajo')],
          ),
      );
      await c.inicializar();
      addTearDown(c.dispose);

      for (final buscar in <BuscadorNota>[
        // La bóveda, tal como pregunta la aplicación.
        (titulo, espacio) => c.notaPorTitulo(titulo, espacio: espacio),
        // Aunque quien busca devolviera cualquiera con ese título.
        (titulo, _) => notas.where((n) => n.titulo == titulo).firstOrNull,
      ]) {
        final incrustadas = PlanIncrustaciones.componer([
          c.notaPorId('a')!,
        ], buscar);
        expect(incrustadas.incluidas.map((i) => i.nota!.id), ['z']);
        expect(incrustadas.avisos.map((i) => (i.destino, i.estado)), [
          ('Borrada', EstadoIncrustacion.sinNota),
          ('Ajena', EstadoIncrustacion.sinNota),
          ('Ajena', EstadoIncrustacion.sinNota),
        ]);
        for (final salida in [
          await html([a], incrustadas: incrustadas),
          await textoPdf([a], incrustadas: incrustadas),
        ]) {
          expect(salida, contains('Del mismo espacio'));
          expect(salida, isNot(contains('En la papelera')));
          expect(salida, isNot(contains('De otro espacio')));
        }
      }
    });
  });

  group('El diálogo', () {
    late SelectorArchivosMemoria selector;
    final imagen = Adjunto.crear(
      'foto.png',
      base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
      ),
    );

    Future<ControladorBoveda> preparar(WidgetTester probador) async {
      probador.view.devicePixelRatio = 1;
      probador.view.physicalSize = const Size(1440, 1000);
      addTearDown(probador.view.resetPhysicalSize);
      addTearDown(probador.view.resetDevicePixelRatio);
      final anterior = FilePickerPlatform.instance;
      selector = SelectorArchivosMemoria();
      FilePickerPlatform.instance = selector;
      addTearDown(() => FilePickerPlatform.instance = anterior);
      final controlador = ControladorBoveda(
        RepositorioMemoria()
          ..guardada = Boveda(
            notas: [
              nota(
                'origen',
                'Origen',
                'Antes\n\n![[Destino]]\n\n![[Plan#Hoy]]\n\n![[Falta]]',
              ),
              nota('destino', 'Destino', 'Texto de destino\n\n![[Origen]]'),
              nota(
                'plan',
                'Plan',
                '## Hoy\n\nTarea de hoy\n\n${imagen.markdown}\n\n'
                    '## Mañana\n\nTarea de mañana',
              ),
              nota('simple', 'Simple', 'Sin nada dentro'),
            ],
            adjuntos: [imagen],
            idSeleccionada: 'simple',
          ),
      );
      await controlador.inicializar();
      addTearDown(controlador.dispose);
      await probador.pumpWidget(AplicacionNotekat(controller: controlador));
      await probador.pumpAndSettle();
      return controlador;
    }

    /// Abre el menú de la nota y elige «Exportar a… → [formato]».
    Future<void> exportar(
      WidgetTester probador,
      String id,
      String formato,
    ) async {
      await probador.tap(
        find.byKey(ValueKey('nota-$id')),
        buttons: kSecondaryMouseButton,
        kind: PointerDeviceKind.mouse,
      );
      await probador.pumpAndSettle();
      for (final texto in ['Exportar a…', formato]) {
        final accion = find.widgetWithText(MenuItemButton, texto);
        await probador.tap(
          accion.evaluate().isNotEmpty ? accion.first : find.text(texto).last,
        );
        await probador.pumpAndSettle();
      }
    }

    Future<void> tecla(WidgetTester probador, LogicalKeyboardKey tecla) async {
      await probador.sendKeyEvent(tecla);
      await probador.pumpAndSettle();
    }

    final dialogo = find.byKey(const Key('dialogo-incrustadas'));
    bool marcada(WidgetTester probador) => probador
        .widget<CheckboxListTile>(find.byKey(const Key('incluir-contenido')))
        .value!;

    testWidgets('Enseña qué entraría y, sin marcar nada, Intro exporta el '
        'enlace de siempre', (probador) async {
      await preparar(probador);
      await exportar(probador, 'origen', 'HTML');
      expect(dialogo, findsOneWidget);
      expect(selector.archivos, isEmpty, reason: 'antes pregunta');
      Finder dentro(String texto) =>
          find.descendant(of: dialogo, matching: find.text(texto));
      expect(dentro('Exportar a HTML'), findsOneWidget);
      expect(dentro('Incluir contenido'), findsOneWidget);
      expect(marcada(probador), isFalse);
      // Qué notas, y de cuál solo una sección.
      expect(dentro('Notas que se incluirían'), findsOneWidget);
      expect(dentro('Destino'), findsOneWidget);
      expect(dentro('Plan: solo la sección «Hoy»'), findsOneWidget);
      // Qué adjuntos arrastran y cómo cambia el archivo.
      expect(dentro('Adjuntos que arrastran: 1'), findsOneWidget);
      expect(dentro('foto.png'), findsOneWidget);
      expect(
        dentro(
          'Con el contenido incluido, el archivo será HTML (ZIP con adjuntos).',
        ),
        findsOneWidget,
      );
      // Lo que no se puede incluir, y dónde está escrito.
      expect(dentro('Avisos'), findsOneWidget);
      expect(
        dentro('«Falta» no existe todavía. — En «Origen»'),
        findsOneWidget,
      );
      expect(
        dentro(
          '«Origen» ya está en el documento: queda un enlace de retorno.'
          ' — En «Destino»',
        ),
        findsOneWidget,
      );

      await tecla(probador, LogicalKeyboardKey.enter);
      expect(dialogo, findsNothing);
      final archivo = selector.archivos.single;
      expect(archivo.nombre, 'Origen.html');
      final salida = utf8.decode(archivo.bytes);
      expect(salida, contains('<p><a>Destino</a></p>'));
      expect(salida, isNot(contains('Texto de destino')));
      expect(salida, isNot(contains('Tarea de hoy')));
      expect(find.text('Exportación completada.'), findsOneWidget);
      expect(probador.takeException(), isNull);
    });

    testWidgets('Con el teclado se marca «Incluir contenido» y se exporta '
        'con lo que anunciaba', (probador) async {
      await preparar(probador);
      await exportar(probador, 'origen', 'HTML');
      // Del botón «Exportar», que tiene el foco, a la casilla.
      await tecla(probador, LogicalKeyboardKey.tab);
      await tecla(probador, LogicalKeyboardKey.space);
      expect(marcada(probador), isTrue);
      await tecla(probador, LogicalKeyboardKey.tab);
      await tecla(probador, LogicalKeyboardKey.tab);
      await tecla(probador, LogicalKeyboardKey.enter);
      expect(dialogo, findsNothing);

      final archivo = selector.archivos.single;
      expect(archivo.nombre, 'Origen.zip');
      final zip = ZipDecoder().decodeBytes(archivo.bytes, verify: true);
      expect(zip.findFile(imagen.rutaExportada), isNotNull);
      final salida = utf8.decode(zip.findFile('Origen.html')!.content);
      expect(salida, contains('Texto de destino'));
      expect(salida, contains('Tarea de hoy'));
      expect(salida, isNot(contains('Tarea de mañana')));
      expect(salida, contains('<a>Falta</a> · «Falta» no existe todavía.'));
      expect(salida, contains('<a href="#origen">Origen</a>'));
      expect(probador.takeException(), isNull);
    });

    testWidgets('Escape cancela: no se exporta nada y se puede volver a '
        'intentar', (probador) async {
      await preparar(probador);
      await exportar(probador, 'origen', 'PDF');
      expect(dialogo, findsOneWidget);
      await tecla(probador, LogicalKeyboardKey.escape);
      expect(dialogo, findsNothing);
      expect(selector.archivos, isEmpty);
      expect(find.text('Exportación completada.'), findsNothing);
      expect(find.textContaining('No se ha podido exportar.'), findsNothing);

      // «Cancelar» hace lo mismo.
      await exportar(probador, 'origen', 'PDF');
      await probador.tap(find.widgetWithText(TextButton, 'Cancelar'));
      await probador.pumpAndSettle();
      expect(selector.archivos, isEmpty);

      // Marcar la casilla y cancelar tampoco deja nada dentro después.
      await exportar(probador, 'origen', 'HTML');
      await probador.tap(find.byKey(const Key('incluir-contenido')));
      await probador.pumpAndSettle();
      expect(marcada(probador), isTrue);
      await tecla(probador, LogicalKeyboardKey.escape);
      await exportar(probador, 'origen', 'HTML');
      expect(marcada(probador), isFalse);
      await tecla(probador, LogicalKeyboardKey.enter);
      expect(
        utf8.decode(selector.archivos.single.bytes),
        isNot(contains('Texto de destino')),
      );
      expect(probador.takeException(), isNull);
    });

    testWidgets('No pregunta en Markdown ni en ODS, ni con notas que no '
        'incrustan nada', (probador) async {
      await preparar(probador);
      await exportar(probador, 'origen', 'Markdown');
      expect(dialogo, findsNothing);
      expect(selector.archivos.single.nombre, 'Origen.md');
      expect(
        utf8.decode(selector.archivos.single.bytes),
        contains('![[Destino]]'),
      );
      await exportar(probador, 'origen', 'ODS');
      expect(dialogo, findsNothing);
      expect(selector.archivos.last.nombre, 'Origen.ods');
      await exportar(probador, 'simple', 'HTML');
      expect(dialogo, findsNothing);
      expect(selector.archivos.last.nombre, 'Simple.html');
      expect(probador.takeException(), isNull);
    });

    testWidgets('Sin nada que incluir, lo avisa y la casilla no se puede '
        'marcar', (probador) async {
      probador.view.devicePixelRatio = 1;
      probador.view.physicalSize = const Size(900, 700);
      addTearDown(probador.view.reset);
      final a = nota('a', 'A', '![[Falta]]');
      bool? elegido;
      await probador.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (contexto) => TextButton(
              onPressed: () async => elegido = await showDialog<bool>(
                context: contexto,
                builder: (_) => DialogoIncrustadas(
                  plan: plan([a], [a]),
                  formato: FormatoExportacion.html,
                ),
              ),
              child: const Text('abrir'),
            ),
          ),
        ),
      );
      await probador.tap(find.text('abrir'));
      await probador.pumpAndSettle();
      expect(
        find.text(
          'No hay nada que incluir: estas incrustaciones quedan como enlaces.',
        ),
        findsOneWidget,
      );
      expect(find.text('Notas que se incluirían'), findsNothing);
      expect(
        probador
            .widget<CheckboxListTile>(
              find.byKey(const Key('incluir-contenido')),
            )
            .onChanged,
        isNull,
      );
      await probador.sendKeyEvent(LogicalKeyboardKey.enter);
      await probador.pumpAndSettle();
      expect(elegido, isFalse);
    });
  });
}

Future<Uint8List> _png(int ancho, int alto) async {
  final grabadora = ui.PictureRecorder();
  ui.Canvas(grabadora).drawRect(
    ui.Rect.fromLTWH(0, 0, ancho.toDouble(), alto.toDouble()),
    ui.Paint()..color = const ui.Color(0xFF7051B8),
  );
  final imagen = await grabadora.endRecording().toImage(ancho, alto);
  final datos = await imagen.toByteData(format: ui.ImageByteFormat.png);
  return datos!.buffer.asUint8List();
}
