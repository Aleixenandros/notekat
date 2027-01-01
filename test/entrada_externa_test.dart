// ignore_for_file: deprecated_member_use
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/aplicacion_notekat.dart';
import 'package:notekat/dominio/enlace_notekat.dart';
import 'package:notekat/entrada/entrada_externa.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';
import 'package:notekat/interfaz/componentes/dialogo_adjuntos.dart';
import 'package:notekat/interfaz/edicion/adjuntos_entrantes.dart';

import 'soporte/repositorio_memoria.dart';

void main() {
  // Android compila cualquier vista, pero el inicio solo pinta unas pocas.
  test('el widget de Android usa vistas que admite el inicio', () {
    for (final nombre in const [
      'widget_notas',
      'widget_contenido',
      'widget_apartado',
      'widget_fila',
    ]) {
      final diseno = File('android/app/src/main/res/layout/$nombre.xml')
          .readAsStringSync();
      final vistas = RegExp(r'<([A-Z]\w*)').allMatches(diseno).map((m) => m[1]);
      expect(vistas, isNotEmpty, reason: nombre);
      expect(
        vistas.toSet().difference({
          'FrameLayout',
          'LinearLayout',
          'RelativeLayout',
          'GridLayout',
          'TextView',
          'ImageView',
          'ImageButton',
          'Button',
        }),
        isEmpty,
        reason: nombre,
      );
    }
  });

  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(GestorIdiomas.instancia.cargar);
  setUp(() => GestorIdiomas.instancia.actual = 'es');

  group('Enlaces notekat://', () {
    test('leen lo que piden, escrito de una forma u otra', () {
      for (final enlace in const [
        'notekat://nueva?titulo=Compra%20%5B1%5D&texto=Pan%0D%0Ay+leche',
        'NOTEKAT://Nueva/?titulo=Compra%20%5B1%5D&texto=Pan%0Ay%20leche',
        'notekat:nueva?titulo=Compra%20%5B1%5D&texto=Pan%0Ay%20leche',
      ]) {
        final leido = EnlaceNotekat.leer(enlace)!;
        expect(leido.peticion, PeticionEnlace.nueva, reason: enlace);
        expect(leido.titulo, 'Compra [1]');
        expect(leido.texto, 'Pan\ny leche');
      }
      expect(EnlaceNotekat.leer('notekat://hoy')!.peticion, PeticionEnlace.hoy);
    });

    test('lo que no se entiende no hace nada', () {
      for (final enlace in const [
        'https://ejemplo.es/nueva',
        'notekat://borrar?titulo=Todo',
        'notekat://',
        'notekat://nueva?texto=%FF%FE',
      ]) {
        expect(EnlaceNotekat.leer(enlace), isNull, reason: enlace);
      }
    });

    test('el texto tiene un tope y no parte caracteres', () {
      final largo = '😀' * EnlaceNotekat.maximoTexto;
      final texto = EnlaceNotekat.leer(
        'notekat://nueva?texto=${Uri.encodeQueryComponent('a$largo')}',
      )!.texto;
      expect(texto.length, lessThanOrEqualTo(EnlaceNotekat.maximoTexto));
      expect(utf8.decode(utf8.encode(texto)), texto);
    });
  });

  test('Los argumentos del escritorio son enlaces o archivos', () {
    EntradaExterna? leer(String argumento) =>
        EntradaExterna.deMapa({'argumento': argumento});
    expect(leer('notekat://hoy')!.enlace, 'notekat://hoy');
    expect(leer('/tmp/Mi nota.md')!.archivos.single.nombre, 'Mi nota.md');
    expect(
      leer('file:///tmp/Mi%20nota.md')!.archivos.single.ruta,
      '/tmp/Mi nota.md',
    );
    expect(leer('https://ejemplo.es/nota.md'), isNull);
    expect(leer(''), isNull);
  });

  test('Una foto sin nombre propio lleva la fecha', () {
    final fecha = DateTime(2026, 3, 4, 5, 6, 7);
    const esperado = 'Foto 2026-03-04 05.06.07.jpg';
    expect(nombreFoto('image_picker_1A2B.jpg', fecha), esperado);
    expect(nombreFoto('1000012345.JPG', fecha), esperado);
    expect(
      nombreFoto('3f0c2a51-8a53-4c0e-9d1e-0a7b6d1f2c3d.jpg', fecha),
      esperado,
    );
    expect(nombreFoto('Playa.jpg', fecha), 'Playa.jpg');
  });

  group('En la pantalla', () {
    const canal = MethodChannel('notekat/entrada');
    late List<Object?> pendientes;
    late Directory carpeta;

    setUp(() {
      pendientes = [];
      carpeta = Directory.systemTemp.createTempSync('notekat_entrada');
    });
    tearDown(() => carpeta.deleteSync(recursive: true));

    File archivo(String nombre, List<int> bytes) =>
        File('${carpeta.path}/$nombre')..writeAsBytesSync(bytes);

    Future<ControladorBoveda> abrir(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, (
        llamada,
      ) async {
        final lista = [...pendientes];
        pendientes.clear();
        return lista;
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          canal,
          null,
        ),
      );
      final c = ControladorBoveda(RepositorioMemoria());
      addTearDown(c.dispose);
      await c.inicializar();
      await tester.pumpWidget(AplicacionNotekat(controller: c));
      await tester.pumpAndSettle();
      return c;
    }

    /// Avisa como lo hace la parte nativa y deja que se lean los archivos.
    Future<void> llega(WidgetTester tester, Map<String, Object?> dato) async {
      pendientes.add(dato);
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        canal.name,
        const StandardMethodCodec().encodeMethodCall(const MethodCall('llega')),
        (_) {},
      );
      await _asentar(tester);
    }

    testWidgets('lo que esperaba al abrir se atiende', (tester) async {
      pendientes.add({'enlace': 'notekat://nueva'});
      final c = await abrir(tester);
      await _asentar(tester);
      expect(c.notaSeleccionada!.titulo, 'Sin título');
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('un enlace con texto pide confirmación', (tester) async {
      final c = await abrir(tester);
      final antes = c.notas.length;
      const enlace = 'notekat://nueva?titulo=Idea&texto=De%20una%20web';
      await llega(tester, {'enlace': enlace});
      expect(find.byKey(const ValueKey('guardar-entrada')), findsOneWidget);
      expect(find.text('De una web'), findsOneWidget);
      // El enlace dice dónde: no se ofrecen otros sitios.
      expect(find.byKey(const ValueKey('destino-hoy')), findsNothing);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(c.notas.length, antes);

      await llega(tester, {'enlace': enlace});
      await tester.tap(find.byKey(const ValueKey('destino-nueva')));
      await _asentar(tester);
      expect(c.notaSeleccionada!.titulo, 'Idea');
      expect(c.notaSeleccionada!.contenido, 'De una web\n');
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('lo compartido va a la nota de hoy o a la abierta', (
      tester,
    ) async {
      final c = await abrir(tester);
      c.crearNota(titulo: 'Lecturas', contenido: 'Pendientes:\n');
      await tester.pumpAndSettle();
      const pagina = {
        'titulo': 'Guía [corta]',
        'texto': 'https://ejemplo.es/guia_(1)',
      };
      await llega(tester, pagina);
      await tester.tap(find.byKey(const ValueKey('destino-abierta')));
      await _asentar(tester);
      const enlace = r'[Guía \[corta\]](https://ejemplo.es/guia_%281%29)';
      expect(c.notaSeleccionada!.titulo, 'Lecturas');
      expect(c.notaSeleccionada!.contenido, 'Pendientes:\n\n$enlace\n');
      // El editor abierto lo enseña y no lo pisa al seguir escribiendo.
      final campo = tester
          .widgetList<EditableText>(find.byType(EditableText))
          .where((e) => e.controller.text.contains('Pendientes:'));
      expect(campo.single.controller.text, c.notaSeleccionada!.contenido);

      await llega(tester, {'texto': 'Llamar al taller'});
      await tester.tap(find.byKey(const ValueKey('destino-hoy')));
      await _asentar(tester);
      expect(c.notaSeleccionada!.carpeta, 'Diario');
      expect(c.notaSeleccionada!.contenido, contains('Llamar al taller'));

      // Con la de hoy abierta no se ofrece dos veces la misma nota.
      await llega(tester, {'texto': 'Comprar pan'});
      expect(find.byKey(const ValueKey('destino-hoy')), findsOneWidget);
      expect(find.byKey(const ValueKey('destino-abierta')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('destino-hoy')));
      await _asentar(tester);
      expect(c.notaSeleccionada!.contenido, contains('Comprar pan'));
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('un .md se abre una sola vez aunque se repita', (tester) async {
      final c = await abrir(tester);
      final antes = c.notas.length;
      final ruta = archivo('Receta.md', utf8.encode('Harina y agua')).path;
      await llega(tester, {'argumento': ruta});
      expect(c.notas.length, antes + 1);
      expect(c.notaSeleccionada!.titulo, 'Receta');
      final id = c.notaSeleccionada!.id;
      c.crearNota(titulo: 'Otra');
      await tester.pumpAndSettle();
      await llega(tester, {'argumento': ruta});
      expect(c.notas.length, antes + 2);
      expect(c.notaSeleccionada!.id, id);
      // El original no se toca: no era una copia para Notekat.
      expect(File(ruta).existsSync(), isTrue);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('una foto compartida se adjunta y su copia se borra', (
      tester,
    ) async {
      final c = await abrir(tester);
      final foto = archivo('Playa.png', base64Decode(_png));
      await llega(tester, {
        'archivos': [
          {'ruta': foto.path, 'nombre': 'Playa.png'},
        ],
        'fallidos': 0,
      });
      expect(find.text('Playa.png'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('destino-nueva')));
      await _asentar(tester);
      expect(c.notaSeleccionada!.titulo, 'Playa');
      expect(c.adjuntosDe(c.notaSeleccionada!).single.nombre, 'Playa.png');
      expect(foto.existsSync(), isFalse);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
    });
  });

  testWidgets('La cámara y las fotos solo se ofrecen en el teléfono', (
    tester,
  ) async {
    final c = ControladorBoveda(RepositorioMemoria());
    addTearDown(c.dispose);
    await c.inicializar();
    final nota = c.crearNota(titulo: 'Fotos');
    Future<void> mostrar(TargetPlatform plataforma) async {
      debugDefaultTargetPlatformOverride = plataforma;
      await tester.pumpWidget(
        MaterialApp(
          home: DialogoAdjuntos(
            key: UniqueKey(),
            controlador: c,
            notaId: nota.id,
            alInsertar: (_) {},
            alQuitar: (_) {},
          ),
        ),
      );
      debugDefaultTargetPlatformOverride = null;
    }

    await mostrar(TargetPlatform.linux);
    expect(find.text('Hacer una foto'), findsNothing);
    await mostrar(TargetPlatform.android);
    expect(find.text('Hacer una foto'), findsOneWidget);
    expect(find.text('Elegir fotos'), findsOneWidget);
    expect(find.text('Añadir archivos'), findsOneWidget);
  });
}

const _png =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';

/// Los archivos se leen de verdad: hace falta tiempo real entre fotogramas.
Future<void> _asentar(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
}
