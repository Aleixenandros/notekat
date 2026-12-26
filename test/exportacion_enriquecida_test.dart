import 'dart:convert';
import 'dart:ui' as ui;

import 'package:archive/archive.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/dominio/adjunto.dart';
import 'package:notekat/dominio/nota.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';
import 'package:notekat/plugins/exportacion_pdf.dart';
import 'package:notekat/plugins/plugin_exportacion.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GestorIdiomas.instancia.cargar());
  tearDown(() => GestorIdiomas.instancia.actual = 'es');
  const plugin = PluginExportacion();

  Nota nota(String id, String titulo, String contenido) => Nota(
    id: id,
    titulo: titulo,
    contenido: contenido,
    creadaEl: DateTime(2026),
    modificadaEl: DateTime(2026),
  );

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
        // Flujos sin comprimir o que no son zlib, como los JPEG.
      }
    }
    return partes.join('\n');
  }

  int imagenes(Uint8List pdf) =>
      RegExp(r'/Subtype\s*/Image').allMatches(latin1.decode(pdf)).length;

  test('El PDF incrusta las imágenes PNG y JPEG y no necesita ZIP', () async {
    final png = Adjunto.crear('foto.png', await _png(40, 20));
    final jpeg = Adjunto.crear('paisaje.jpg', _jpeg);
    final fuente = nota(
      'a',
      'Con imágenes',
      'Antes ${png.markdown} después\n\n- ${jpeg.markdown}\n',
    );
    final sin = await plugin.exportar([
      nota('b', 'Sin', 'Texto'),
    ], FormatoExportacion.pdf);
    expect(imagenes(sin.bytes), 0);

    final archivo = await plugin.exportar(
      [fuente],
      FormatoExportacion.pdf,
      adjuntos: [png, jpeg],
    );
    expect(archivo.tipoMime, 'application/pdf');
    expect(archivo.nombre, 'Con imágenes.pdf');
    expect(imagenes(archivo.bytes), greaterThanOrEqualTo(2));
    expect(archivo.bytes.length, greaterThan(sin.bytes.length));
    expect(
      plugin.saleComoZip([fuente], FormatoExportacion.pdf, adjuntos: [png]),
      isTrue,
      reason: 'falta el JPEG',
    );
    expect(
      plugin.saleComoZip(
        [fuente],
        FormatoExportacion.pdf,
        adjuntos: [png, jpeg],
      ),
      isFalse,
    );
  });

  test(
    'Lo que no se imprime viaja en el ZIP, junto al PDF con imágenes',
    () async {
      final png = Adjunto.crear('foto.png', await _png(10, 10));
      final informe = Adjunto.crear('informe.pdf', utf8.encode('%PDF-1.7\nx'));
      final fuente = nota(
        'a',
        'Mixta',
        '${png.markdown}\n\nVer [el informe](${informe.enlace}).',
      );
      final salida = await plugin.exportar(
        [fuente],
        FormatoExportacion.pdf,
        adjuntos: [png, informe],
      );
      expect(salida.tipoMime, 'application/zip');
      final zip = ZipDecoder().decodeBytes(salida.bytes, verify: true);
      final documento = zip.findFile('Mixta.pdf')!.content;
      expect(imagenes(documento), greaterThanOrEqualTo(1));
      expect(zip.findFile(informe.rutaExportada)!.content, informe.bytes);
      expect(zip.findFile(png.rutaExportada), isNotNull);

      // Una imagen solo enlazada no está en el PDF: también va aparte.
      final enlazada = nota('b', 'Enlace', '[foto](${png.enlace})');
      expect(
        (await plugin.exportar(
          [enlazada],
          FormatoExportacion.pdf,
          adjuntos: [png],
        )).tipoMime,
        'application/zip',
      );
    },
  );

  test('Las fuentes se leen una sola vez', () async {
    final lecturas = <String>[];
    final anterior = FuentesPdf.leer;
    FuentesPdf.leer = (ruta) {
      lecturas.add(ruta);
      return rootBundle.load(ruta);
    };
    addTearDown(() {
      FuentesPdf.leer = anterior;
      FuentesPdf.olvidar();
    });
    FuentesPdf.olvidar();
    for (var i = 0; i < 3; i++) {
      await plugin.exportar([
        nota('a', 'A', '**uno** _dos_'),
      ], FormatoExportacion.pdf);
    }
    expect(lecturas, [FuentesPdf.rutaTexto, FuentesPdf.rutaMono]);

    // Un fallo no se queda guardado: la siguiente vez se reintenta.
    FuentesPdf.olvidar();
    FuentesPdf.leer = (ruta) async => throw StateError('sin recursos');
    await expectLater(
      plugin.exportar([nota('a', 'A', 'x')], FormatoExportacion.pdf),
      throwsStateError,
    );
    FuentesPdf.leer = anterior;
    expect(
      (await plugin.exportar([
        nota('a', 'A', 'x'),
      ], FormatoExportacion.pdf)).tipoMime,
      'application/pdf',
    );
  });

  test(
    'El PDF da formato en línea, listas anidadas, casillas y enlaces',
    () async {
      final archivo = await plugin.exportar([
        nota(
          'a',
          'Formato',
          'Texto **negrita** y *cursiva* con `codigo` y '
              '[web](https://ejemplo.es) y [[Otra|la otra]].\n\n'
              '- uno\n  - anidado\n- [ ] pendiente\n- [x] hecha\n',
        ),
        nota('b', 'Otra', 'Destino'),
      ], FormatoExportacion.pdf);
      final pdf = legible(archivo.bytes);
      // Negrita sintetizada: relleno y trazo.
      expect(pdf, contains('2 Tr'));
      // Cursiva sintetizada: inclinación de 0,2 sobre la línea base.
      expect(
        pdf,
        matches(RegExp(r'1(\.0+)? 0(\.0+)? 0\.2 1(\.0+)? [-\d.]+ 0(\.0+)? cm')),
      );
      expect(pdf, contains('/URI(https://ejemplo.es)'));
      // El enlace interno lleva al ancla de la otra nota.
      expect(pdf, contains('/S/GoTo/D(nota-b)'));
      expect(pdf, contains('(nota-b)<</D['));
      // Dos casillas, una con su marca.
      expect(RegExp(r' re S').allMatches(pdf), hasLength(2));
      expect(pdf, matches(RegExp(r'1\.3 w [\d.]+ [\d.]+ m [\d.]+ [\d.]+ l')));
      // La lista anidada se sangra respecto a la de fuera.
      expect(pdf, contains('1 0 0 1 58 '));
    },
  );

  test('El PDF colorea el código de un lenguaje conocido', () async {
    Future<String> pdfDe(String lenguaje) async => legible(
      (await plugin.exportar([
        nota('a', 'A', '```$lenguaje\n/* dos\nlíneas */\nconst a = 1;\n```'),
      ], FormatoExportacion.pdf)).bytes,
    );
    // El rojo de las palabras clave, 0xCF222E.
    final rojo = RegExp(r'0\.811\d* 0\.133\d* 0\.18\d* rg');
    expect(await pdfDe('js'), matches(rojo));
    expect(await pdfDe(''), isNot(matches(rojo)));
  });

  test('El HTML enlaza las notas del mismo archivo con anclas', () async {
    final html = utf8.decode(
      (await plugin.exportar([
        nota(
          'uno',
          'Primera',
          'Ver [[Segunda]], [[segunda|el alias]] y [[Ausente]].\n\n'
              '`[[Segunda]]`',
        ),
        nota('dos', 'Segunda', 'Vuelta a [[Primera]].'),
      ], FormatoExportacion.html)).bytes,
    );
    expect(html, contains('<article id="dos">'));
    expect(html, contains('<a href="#dos">Segunda</a>'));
    expect(html, contains('<a href="#dos">el alias</a>'));
    expect(html, contains('<a href="#uno">Primera</a>'));
    expect(html, contains('<a>Ausente</a>'));
    expect(html, contains('<code>[[Segunda]]</code>'));
  });

  test('HTML y ODS usan el idioma activo', () async {
    GestorIdiomas.instancia.actual = 'en';
    final fuente = nota('a', 'A', 'Texto');
    final html = utf8.decode(
      (await plugin.exportar([fuente], FormatoExportacion.html)).bytes,
    );
    expect(html, startsWith('<!doctype html><html lang="en">'));
    final ods = ZipDecoder().decodeBytes(
      (await plugin.exportar([fuente], FormatoExportacion.ods)).bytes,
    );
    final contenido = utf8.decode(ods.findFile('content.xml')!.content);
    expect(t('Título'), isNot('Título'));
    expect(contenido, contains('>${t('Título')}<'));
    expect(contenido, contains('table:name="${t('Notas')}"'));
  });

  test('La etiqueta del menú dice qué archivo saldrá', () async {
    final png = Adjunto.crear('foto.png', await _png(4, 4));
    final informe = Adjunto.crear('informe.pdf', utf8.encode('%PDF-1.7\nx'));
    final simple = nota('s', 'S', 'Texto');
    final conImagen = nota('i', 'I', png.markdown);
    final conArchivo = nota('f', 'F', informe.markdown);
    final adjuntos = [png, informe];
    String etiqueta(FormatoExportacion formato, List<Nota> notas) =>
        plugin.etiquetaFormato(formato, notas, adjuntos: adjuntos);

    expect(etiqueta(FormatoExportacion.html, [simple]), 'HTML');
    expect(etiqueta(FormatoExportacion.markdown, [simple]), 'Markdown');
    expect(
      etiqueta(FormatoExportacion.markdown, [simple, simple]),
      'Markdown (ZIP)',
    );
    expect(
      etiqueta(FormatoExportacion.html, [conImagen]),
      'HTML (ZIP con adjuntos)',
    );
    expect(
      etiqueta(FormatoExportacion.ods, [conImagen]),
      'ODS (ZIP con adjuntos)',
    );
    expect(etiqueta(FormatoExportacion.pdf, [conImagen]), 'PDF');
    expect(
      etiqueta(FormatoExportacion.pdf, [conArchivo]),
      'PDF (ZIP con adjuntos)',
    );

    // La etiqueta y lo que sale coinciden en todos los casos.
    for (final notas in [
      [simple],
      [simple, simple],
      [conImagen],
      [conArchivo],
      [conImagen, conArchivo],
    ]) {
      for (final formato in FormatoExportacion.values) {
        final archivo = await plugin.exportar(
          notas,
          formato,
          adjuntos: adjuntos,
        );
        expect(
          archivo.tipoMime == 'application/zip',
          plugin.saleComoZip(notas, formato, adjuntos: adjuntos),
          reason: '$formato con ${notas.map((n) => n.id)}',
        );
      }
    }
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

/// JPEG de 8×6 píxeles.
final _jpeg = base64Decode(
  '/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDABALDA4MChAODQ4SERATGCgaGBYWGDEjJR0oOjM9'
  'PDkzODdASFxOQERXRTc4UG1RV19iZ2hnPk1xeXBkeFxlZ2P/2wBDARESEhgVGC8aGi9jQjhC'
  'Y2NjY2NjY2NjY2NjY2NjY2NjY2NjY2NjY2NjY2NjY2NjY2NjY2NjY2NjY2NjY2NjY2P/wAAR'
  'CAAGAAgDASIAAhEBAxEB/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL/8QAtRAA'
  'AgEDAwIEAwUFBAQAAAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JyggkK'
  'FhcYGRolJicoKSo0NTY3ODk6Q0RFRkdISUpTVFVWV1hZWmNkZWZnaGlqc3R1dnd4eXqDhIWG'
  'h4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uHi4+Tl'
  '5ufo6erx8vP09fb3+Pn6/8QAHwEAAwEBAQEBAQEBAQAAAAAAAAECAwQFBgcICQoL/8QAtREA'
  'AgECBAQDBAcFBAQAAQJ3AAECAxEEBSExBhJBUQdhcRMiMoEIFEKRobHBCSMzUvAVYnLRChYk'
  'NOEl8RcYGRomJygpKjU2Nzg5OkNERUZHSElKU1RVVldYWVpjZGVmZ2hpanN0dXZ3eHl6goOE'
  'hYaHiImKkpOUlZaXmJmaoqOkpaanqKmqsrO0tba3uLm6wsPExcbHyMnK0tPU1dbX2Nna4uPk'
  '5ebn6Onq8vP09fb3+Pn6/9oADAMBAAIRAxEAPwDEooor1zgP/9k=',
);
