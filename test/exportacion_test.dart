import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/dominio/nota.dart';
import 'package:notekat/plugins/ajustes_exportacion.dart';
import 'package:notekat/plugins/plugin_exportacion.dart';
import 'package:xml/xml.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final nota = Nota(
    id: 'exportacion',
    titulo: 'Diseño y acción',
    creadaEl: DateTime(2026),
    modificadaEl: DateTime(2026),
    contenido: '# Título\n\nUna **idea** con ñ y áéíóú.\n\n- Uno\n- Dos\n\n| Columna | Valor |\n| --- | --- |\n| Prueba | 42 |',
  );
  final plugin = PluginExportacion();

  test('Exporta Markdown sin modificar el contenido', () async {
    final archivo = await plugin.exportar([nota], FormatoExportacion.markdown);
    expect(utf8.decode(archivo.bytes), nota.contenido);
    expect(archivo.nombre, 'Diseño y acción.md');
  });

  test('La marca de agua y los demás ajustes son opcionales', () async {
    expect(AjustesExportacion.desde(const {}).marca, isNull);
    expect(
      AjustesExportacion.desde(const {'exp_marca': true}).marca,
      'Notekat',
    );
    // Un valor ajeno no impide exportar.
    expect(
      AjustesExportacion.desde(const {'exp_papel': 'x', 'exp_titulo': 3})
          .titulo,
      isTrue,
    );
    Future<String> html(AjustesExportacion ajustes) async => utf8.decode(
      (await plugin.exportar(
        [nota.copiar(carpeta: 'Ideas')],
        FormatoExportacion.html,
        ajustes: ajustes,
      )).bytes,
    );
    final normal = await html(const AjustesExportacion());
    expect(normal, isNot(contains('class="marca"')));
    expect(normal, contains('<h1>Diseño y acción</h1>'));
    final marcado = await html(
      const AjustesExportacion(
        marcaAgua: true,
        textoMarca: '<b>Borrador</b>',
        titulo: false,
        datos: true,
      ),
    );
    expect(marcado, contains('&lt;b&gt;Borrador'));
    expect(marcado, isNot(contains('<b>Borrador')));
    expect(marcado, isNot(contains('<h1>Diseño y acción</h1>')));
    expect(marcado, contains('Ideas · '));

    Future<String> pdf(AjustesExportacion ajustes) async => latin1.decode(
      (await plugin.exportar(
        [nota],
        FormatoExportacion.pdf,
        ajustes: ajustes,
      )).bytes,
    );
    final simple = await pdf(const AjustesExportacion());
    final completo = await pdf(
      const AjustesExportacion(
        marcaAgua: true,
        textoMarca: 'Confidencial ñ',
        papel: PapelExportacion.a5,
        horizontal: true,
        paginas: false,
        datos: true,
      ),
    );
    final caja = RegExp(r'/MediaBox\s*\[0 0 ([\d.]+) ([\d.]+)\]');
    final a4 = caja.firstMatch(simple)!, a5 = caja.firstMatch(completo)!;
    expect(double.parse(a4[1]!), closeTo(595, 1));
    expect(double.parse(a5[1]!), closeTo(595, 1));
    expect(double.parse(a5[2]!), closeTo(420, 1));
    final salida = Platform.environment['NOTEKAT_PDF_PRUEBA'];
    if (salida != null) {
      for (final horizontal in [false, true]) {
        final archivo = await plugin.exportar(
          [nota],
          FormatoExportacion.pdf,
          ajustes: AjustesExportacion(
            marcaAgua: true,
            textoMarca: horizontal
                ? 'Muy confidencial, no difundir'
                : 'Borrador',
            horizontal: horizontal,
            datos: true,
          ),
        );
        File('$salida/$horizontal.pdf').writeAsBytesSync(archivo.bytes);
      }
      File('$salida/m.html').writeAsStringSync(marcado);
    }
  });

  test('HTML elimina scripts y enlaces ejecutables', () async {
    final maliciosa = nota.copiar(
      contenido: '<script>alert(1)</script>\n\n[Mal](javascript:alert%281%29)\n\n**Bien**',
    );
    final archivo = await plugin.exportar([maliciosa], FormatoExportacion.html);
    final html = utf8.decode(archivo.bytes);
    expect(html, isNot(contains('<script>')));
    expect(html, isNot(contains('href="javascript:')));
    expect(html, contains('<strong>Bien</strong>'));
    expect(html, contains('Content-Security-Policy'));
  });

  test(
    'ODS contiene un manifiesto y celdas de texto Unicode, sin fórmulas',
    () async {
      final archivo = await plugin.exportar([
        nota.copiar(titulo: '=1+1'),
      ], FormatoExportacion.ods);
      final zip = ZipDecoder().decodeBytes(archivo.bytes, verify: true);
      expect(zip.files.first.name, 'mimetype');
      final contenido = utf8.decode(zip.findFile('content.xml')!.content);
      final xml = XmlDocument.parse(contenido);
      expect(xml.findAllElements('table:table-row'), hasLength(2));
      expect(contenido, contains('office:value-type="string"'));
      expect(contenido, contains('=1+1'));
      expect(contenido, isNot(contains('table:formula')));
      expect(zip.findFile('META-INF/manifest.xml'), isNotNull);
      await Directory('build/pruebas').create(recursive: true);
      await File('build/pruebas/notas.ods').writeAsBytes(archivo.bytes);
    },
  );

  test('PDF genera un documento paginado con fuentes y acentos', () async {
    final archivo = await plugin.exportar([nota], FormatoExportacion.pdf);
    expect(ascii.decode(archivo.bytes.take(5).toList()), '%PDF-');
    expect(archivo.bytes.length, greaterThan(2000));
    await Directory('build/pruebas').create(recursive: true);
    await File('build/pruebas/notas.pdf').writeAsBytes(archivo.bytes);
  });

  test('HTML conserva los saltos de línea fuera del código', () async {
    final html = utf8.decode(
      (await plugin.exportar([
        nota.copiar(
          contenido: 'uno\r\ndos\n\n- tres\n  cuatro\n\n```\nx\ny\n```',
        ),
      ], FormatoExportacion.html)).bytes,
    );
    expect(html, contains('<p>uno<br>dos</p>'));
    expect(html, contains('<li>tres<br>cuatro</li>'));
    expect(html, contains('<code>x\ny'));
  });

  test('PDF admite emoticonos en el título y el texto', () async {
    final archivo = await plugin.exportar([
      nota.copiar(titulo: '🚀 Viaje', contenido: '# 😀 Hola\n\n- ✅ listo ❤️'),
    ], FormatoExportacion.pdf);
    expect(utf8.decode(archivo.bytes.take(4).toList()), '%PDF');
  });
}
