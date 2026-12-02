// ignore_for_file: deprecated_member_use
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/aplicacion_notekat.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';
import 'package:notekat/plugins/paquetes/fichas_integradas.dart';
import 'package:notekat/plugins/paquetes/manifiesto_plugin.dart';
import 'package:notekat/plugins/paquetes/paquete_plugin.dart';
import 'package:notekat/plugins/registro_plugins.dart';

import 'soporte/repositorio_memoria.dart';
import 'soporte/selector_archivos_memoria.dart';

String ficha({
  String id = 'actas',
  String version = '1.0.0',
  String autor = 'Ana',
  String extra = '',
  String contenido =
      '<plantilla archivo="p/acta.md"><titulo>Acta</titulo></plantilla>',
}) =>
    '<plugin formato="1" id="$id" version="$version">'
    '<nombre>Actas</nombre><nombre idioma="en">Minutes</nombre>'
    '<autor>$autor</autor><licencia>MIT</licencia>$extra'
    '<contenido>$contenido</contenido></plugin>';

Uint8List zip(String xml, {Map<String, String>? archivos, String en = ''}) {
  final paquete = Archive()
    ..addFile(ArchiveFile.string('${en}plugin.xml', xml));
  for (final a in (archivos ?? {'p/acta.md': '# Acta {{fecha}}'}).entries) {
    paquete.addFile(ArchiveFile.string('$en${a.key}', a.value));
  }
  return Uint8List.fromList(ZipEncoder().encode(paquete));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GestorIdiomas.instancia.cargar());

  test(
    'Cada plugin integrado tiene su ficha y coincide con el código',
    () async {
      final fichas = await FichasIntegradas.cargar();
      for (final plugin in RegistroPlugins.integrados) {
        final f = fichas[plugin.identificador]!;
        expect(f.id, plugin.identificador);
        expect(f.tipo, TipoPlugin.integrado);
        expect(f.nombre, plugin.nombre);
        expect(f.descripcion, plugin.descripcion);
        expect(f.autor, isNotEmpty);
      }
    },
  );

  test('Exportar y volver a leer no pierde nada', () {
    final paquete = PaquetePlugin.leer(zip(ficha(), en: 'carpeta/'));
    expect(paquete.manifiesto.nombreEn('en'), 'Minutes');
    expect(paquete.manifiesto.nombreEn('fr'), 'Actas');
    final copia = PaquetePlugin.leer(paquete.aZip());
    expect(copia.manifiesto.aXml(), paquete.manifiesto.aXml());
    expect(copia.archivos, paquete.archivos);
    expect(paquete.nombreArchivo, 'notekat-plugin-actas-1.0.0.zip');
    expect(
      PaquetePlugin.desdeJson(jsonDecode(jsonEncode(paquete.aJson())))!
          .archivos,
      paquete.archivos,
    );
    expect(
      rellenar(
        '{{fecha}} {{hora}} {{titulo}}',
        DateTime(2026, 1, 2, 3, 4),
        titulo: 'X',
      ),
      '2026-01-02 03:04 X',
    );
  });

  test('Rechaza lo dañado, lo desmedido y lo que sale del paquete', () {
    void falla(Uint8List bytes) =>
        expect(() => PaquetePlugin.leer(bytes), throwsFormatException);
    falla(Uint8List.fromList(utf8.encode('hola')));
    falla(Uint8List.fromList([0x50, 0x4B, 3, 4, 9, 9]));
    falla(zip(ficha(), archivos: {}));
    falla(zip(ficha(id: 'Mal Id')));
    falla(zip(ficha(version: '1.0')));
    falla(zip(ficha(autor: '')));
    falla(zip('<!DOCTYPE x [<!ENTITY a "b">]>${ficha()}'));
    falla(zip(ficha(extra: '<web>javascript:alert(1)</web>')));
    falla(zip(ficha(contenido: '<codigo archivo="a.txt"/>')));
    falla(zip(ficha(contenido: '')));
    falla(
      zip(
        ficha(
          contenido: '<ajuste clave="plugin_x" tipo="logico" valor="true"/>',
        ),
      ),
    );
    for (final ruta in ['../acta.md', '/acta.md', 'p/../../a.md', 'p/a.exe']) {
      falla(
        zip(
          ficha(
            contenido:
                '<plantilla archivo="$ruta"><titulo>A</titulo></plantilla>',
          ),
          archivos: {ruta: 'x'},
        ),
      );
    }
    falla(zip(ficha(), archivos: {'p/acta.md': 'x' * 300000}));
    falla(
      zip(
        ficha(
          contenido:
              '<proyecto archivo="p/a.xml"><titulo>A</titulo></proyecto>',
        ),
        archivos: {'p/a.xml': '<nada/>'},
      ),
    );
    expect(PluginsInstalados.desde(const {'plugins_importados': 3}), isEmpty);
    expect(
      VersionPlugin.leer('1.10.0').compareTo(VersionPlugin.leer('1.9.9')),
      greaterThan(0),
    );
  });

  test('Un plugin integrado exporta ajustes, nunca cuentas', () async {
    final fichas = await FichasIntegradas.cargar();
    final paquete = paqueteIntegrado(
      RegistroPlugins.calendario,
      fichas['calendario']!,
      const {
        'cal_lunes': false,
        'cal_google_id': 'persona@example.com',
        'sinc_clave': 'secreto',
      },
    );
    final xml = PaquetePlugin.leer(paquete.aZip()).manifiesto.aXml();
    expect(xml, isNot(contains('example.com')));
    expect(paquete.manifiesto.ajustes['cal_lunes'], isFalse);
    final c = ControladorBoveda(RepositorioMemoria());
    await c.inicializar();
    addTearDown(c.dispose);
    c.importarPlugin(paquete);
    expect(c.preferencias['cal_lunes'], isFalse);
    // Solo se admiten ajustes propios y del tipo esperado.
    final ajena = fichas['calendario']!.con(
      ajustes: {'cal_lunes': 'no', 'modo': true},
    );
    expect(ajustesAdmitidos(RegistroPlugins.calendario, ajena), isEmpty);
    expect(RegistroPlugins.sincronizacion.ajustesExportables, isEmpty);
  });

  group('Interfaz', () {
    late SelectorArchivosMemoria selector;
    Future<ControladorBoveda> abrir(WidgetTester p) async {
      final anterior = FilePickerPlatform.instance;
      selector = SelectorArchivosMemoria();
      FilePickerPlatform.instance = selector;
      addTearDown(() => FilePickerPlatform.instance = anterior);
      p.view.devicePixelRatio = 1;
      p.view.physicalSize = const Size(1280, 2400);
      addTearDown(p.view.reset);
      GestorIdiomas.instancia.actual = 'es';
      await p.runAsync(FichasIntegradas.cargar);
      final c = ControladorBoveda(RepositorioMemoria());
      await c.inicializar();
      addTearDown(c.dispose);
      await p.pumpWidget(AplicacionNotekat(controller: c));
      await p.pumpAndSettle();
      await p.tap(find.byTooltip('Opciones'));
      await p.pumpAndSettle();
      await p.tap(find.byKey(const Key('opciones-plugins')));
      await p.pumpAndSettle();
      await p.runAsync(() => Future<void>.delayed(Duration.zero));
      await p.pumpAndSettle();
      return c;
    }

    Future<void> importar(WidgetTester p, Uint8List bytes) async {
      selector.seleccionados = [ArchivoSeleccionadoMemoria('p.zip', bytes)];
      await p.tap(find.byKey(const Key('importar-plugin')));
      await p.pumpAndSettle();
    }

    testWidgets('Importa, actualiza, usa, exporta y desinstala', (p) async {
      final c = await abrir(p);
      expect(find.textContaining('Versión 1.1.0 · '), findsOneWidget);
      await importar(p, zip(ficha()));
      expect(find.text('Ana'), findsOneWidget);
      expect(find.text('MIT'), findsOneWidget);
      await p.tap(find.byKey(const Key('confirmar-importar-plugin')));
      await p.pumpAndSettle();
      expect(find.byKey(const ValueKey('importado-actas')), findsOneWidget);

      await importar(p, zip(ficha(version: '1.2.0', autor: 'Otra persona')));
      expect(
        find.text('Se actualizará de la versión 1.0.0 a la 1.2.0.'),
        findsOneWidget,
      );
      expect(find.textContaining('de otro autor'), findsOneWidget);
      await p.tap(find.byKey(const Key('confirmar-importar-plugin')));
      await p.pumpAndSettle();
      expect(
        PluginsInstalados.desde(c.preferencias).single.manifiesto.version
            .toString(),
        '1.2.0',
      );

      await p.tap(find.byKey(const Key('exportar-plugin-actas')));
      await p.pumpAndSettle();
      expect(
        PaquetePlugin.leer(selector.archivos.single.bytes).manifiesto.id,
        'actas',
      );

      expect(
        PluginsInstalados.aportes(c.preferencias, TipoAporte.plantilla),
        hasLength(1),
      );
      await p.tap(find.byKey(const Key('activar-importado-actas')));
      await p.pumpAndSettle();
      expect(
        PluginsInstalados.aportes(c.preferencias, TipoAporte.plantilla),
        isEmpty,
      );

      await p.tap(find.byKey(const Key('desinstalar-actas')));
      await p.pumpAndSettle();
      await p.tap(find.widgetWithText(FilledButton, 'Desinstalar'));
      await p.pumpAndSettle();
      expect(PluginsInstalados.desde(c.preferencias), isEmpty);
      expect(p.takeException(), isNull);
    });

    testWidgets('Importar está a la vista y los integrados exportan ajustes', (
      p,
    ) async {
      final c = await abrir(p);
      // Sin nada importado, el apartado ya explica qué se puede añadir.
      final apartado = find.text('Importados');
      final importar = find.byKey(const Key('importar-plugin'));
      expect(apartado, findsOneWidget);
      expect(
        find.textContaining('aportan módulos, plantillas'),
        findsOneWidget,
      );
      expect(p.widget(importar), isA<FilledButton>());
      expect(
        p.getTopLeft(importar).dy,
        inInclusiveRange(
          p.getTopLeft(apartado).dy,
          p.getTopLeft(find.text('Incluidos en Notekat')).dy,
        ),
      );
      expect(find.text('Exportar'), findsNothing);

      // Un plugin de Notekat no viaja en el paquete: solo sus ajustes.
      c.configurar('cal_lunes', false);
      await p.pumpAndSettle();
      final exportar = find.byKey(const Key('exportar-plugin-calendario'));
      expect(
        find.descendant(of: exportar, matching: find.text('Exportar ajustes')),
        findsOneWidget,
      );
      await p.tap(exportar);
      await p.pumpAndSettle();
      final paquete = PaquetePlugin.leer(selector.archivos.single.bytes);
      expect(paquete.manifiesto.tipo, TipoPlugin.integrado);
      expect(paquete.manifiesto.ajustes['cal_lunes'], isFalse);
      expect(paquete.archivos, isEmpty);
      // Sin ajustes que compartir no hay nada que exportar.
      expect(
        find.byKey(const Key('exportar-plugin-sincronizacion')),
        findsNothing,
      );
      expect(p.takeException(), isNull);
    });

    testWidgets('Avisa si el paquete no sirve o suplanta a otro', (p) async {
      final c = await abrir(p);
      await importar(p, Uint8List.fromList(utf8.encode('x')));
      expect(
        find.text('El archivo plugin.xml no es un XML válido.'),
        findsOneWidget,
      );
      await importar(p, zip(ficha(id: 'exportacion')));
      expect(
        find.text('Ese identificador es de un plugin de Notekat.'),
        findsOneWidget,
      );
      await importar(p, zip(ficha(extra: '<notekat minima="99.0.0"/>')));
      expect(find.textContaining('versión más reciente'), findsOneWidget);
      expect(PluginsInstalados.desde(c.preferencias), isEmpty);
    });

    testWidgets('Crea un plugin con una nota', (p) async {
      final c = await abrir(p);
      c.crearNota(titulo: 'Guion', contenido: 'Hola {{titulo}}');
      await p.pumpAndSettle();
      await p.tap(find.byKey(const Key('crear-plugin')));
      await p.pumpAndSettle();
      await p.tap(find.byKey(const Key('crear-plugin-aceptar')));
      await p.pumpAndSettle();
      expect(find.byKey(const Key('error-plugin')), findsOneWidget);
      await p.enterText(
        find.byKey(const Key('plugin-nombre')),
        'Guiones de Íñigo',
      );
      await p.enterText(find.byKey(const Key('plugin-autor')), 'Íñigo');
      await p.tap(find.byKey(const Key('plugin-lista-Plantillas de nota')));
      await p.pumpAndSettle();
      await p.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Guion'),
        ),
      );
      await p.pumpAndSettle();
      await p.tap(find.byKey(const Key('crear-plugin-aceptar')));
      await p.pumpAndSettle();
      final creado = PaquetePlugin.leer(selector.archivos.single.bytes);
      expect(creado.manifiesto.id, 'guiones-de-inigo');
      expect(creado.archivos.values.single, 'Hola {{titulo}}');
      expect(p.takeException(), isNull);
    });
  });
}
