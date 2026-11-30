// ignore_for_file: deprecated_member_use
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/aplicacion_notekat.dart';
import 'package:notekat/dominio/espacio.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';
import 'package:notekat/interfaz/componentes/numeros_linea.dart';

import 'soporte/repositorio_memoria.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GestorIdiomas.instancia.cargar());

  Future<ControladorBoveda> preparar(
    WidgetTester p, {
    Size tamano = const Size(1280, 800),
  }) async {
    p.view.devicePixelRatio = 1;
    p.view.physicalSize = tamano;
    addTearDown(p.view.reset);
    GestorIdiomas.instancia.actual = 'es';
    final c = ControladorBoveda(RepositorioMemoria());
    await c.inicializar();
    addTearDown(c.dispose);
    await p.pumpWidget(
      RepaintBoundary(child: AplicacionNotekat(controller: c)),
    );
    await p.pumpAndSettle();
    return c;
  }

  Future<void> soltar(WidgetTester p, String metodo, Object datos) =>
      p.binding.defaultBinaryMessenger.handlePlatformMessage(
        'desktop_drop',
        const StandardMethodCodec().encodeMethodCall(MethodCall(metodo, datos)),
        (_) {},
      );

  testWidgets('Soltar archivos Markdown en la columna los importa', (p) async {
    final c = await preparar(p);
    final carpeta = Directory.systemTemp.createTempSync('notekat-soltar-');
    addTearDown(() => carpeta.deleteSync(recursive: true));
    final rutas = [
      for (final (nombre, texto) in [
        ('Idea ñ.md', '﻿# Hola'),
        ('Otra.MARKDOWN', 'dos'),
        ('foto.png', 'no'),
      ])
        (File('${carpeta.path}/$nombre')..writeAsStringSync(texto)).path,
    ];
    final antes = c.todasLasNotas.length;
    final dentro = p.getCenter(find.byKey(const Key('columna-boveda')));
    final punto = [dentro.dx, dentro.dy];
    await soltar(p, 'entered', punto);
    await soltar(p, 'updated', punto);
    await p.pump();
    expect(find.byKey(const Key('zona-soltar')), findsOneWidget);
    await soltar(p, 'exited', <double>[]);
    await p.pump();
    expect(find.byKey(const Key('zona-soltar')), findsNothing);

    await soltar(p, 'entered', punto);
    await soltar(p, 'updated', punto);
    await p.runAsync(() async {
      await soltar(p, 'performOperation', rutas);
      for (var i = 0; i < 40 && c.todasLasNotas.length < antes + 2; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 25));
      }
    });
    await p.pumpAndSettle();
    expect(find.byKey(const Key('zona-soltar')), findsNothing);
    expect(c.todasLasNotas.length, antes + 2);
    final nueva = c.todasLasNotas.firstWhere((n) => n.titulo == 'Idea ñ');
    expect(nueva.contenido, '# Hola');
    expect(c.todasLasNotas.any((n) => n.titulo == 'foto'), isFalse);

    // Fuera de la columna no se importa.
    await soltar(p, 'entered', [1200.0, 400.0]);
    await soltar(p, 'updated', [1200.0, 400.0]);
    await p.runAsync(() async {
      await soltar(p, 'performOperation', rutas);
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await p.pumpAndSettle();
    expect(c.todasLasNotas.length, antes + 2);
    expect(p.takeException(), isNull);
  });

  testWidgets('Los números de línea siguen al texto', (p) async {
    final c = await preparar(p);
    c.crearNota(
      titulo: 'Líneas',
      contenido: 'uno\n${'palabra ' * 60}\ntres\n\ncinco',
    );
    c.cambiarModoEditor(ModoEditor.editar);
    await p.pumpAndSettle();
    expect(find.byKey(const Key('numeros-linea')), findsNothing);
    final campo = find.byKey(const Key('markdown-editor'));
    final izquierda = p.getTopLeft(campo).dx;
    await p.tap(campo);
    await p.enterText(campo, '${p.widget<TextField>(campo).controller!.text}!');
    await p.tap(find.byKey(const Key('alternar-numeros')));
    await p.pumpAndSettle();
    expect(c.numerosLinea, isTrue);
    expect(p.getTopLeft(campo).dx, greaterThan(izquierda));
    expect(
      p.getTopLeft(find.byKey(const Key('numeros-linea'))).dy,
      closeTo(p.getTopLeft(campo).dy, 1),
    );
    // El campo no pierde el texto ni el historial al mostrarlos.
    expect(c.notaSeleccionada!.contenido, endsWith('cinco!'));
    // Cinco líneas, aunque la segunda ocupe varios renglones.
    final editable = p.allRenderObjects.whereType<RenderEditable>().firstWhere(
      (e) => e.plainText.startsWith('uno'),
    );
    final lineas = lineasTexto(editable, desde: 0, hasta: 9999).toList();
    expect(lineas.map((l) => l.numero), [1, 2, 3, 4, 5]);
    final alto = lineas[1].centro - lineas[0].centro;
    expect(lineas[2].centro - lineas[1].centro, greaterThan(alto * 2));
    expect(lineas[3].centro - lineas[2].centro, closeTo(alto, .5));
    expect(
      lineasTexto(editable, desde: 0, hasta: alto * .4).map((l) => l.numero),
      [1],
    );
    await p.enterText(campo, 'x\n' * 1200);
    await p.pumpAndSettle();
    expect(p.takeException(), isNull);
    final salida = Platform.environment['NOTEKAT_CAPTURAS'];
    if (salida != null) {
      for (final (nombre, fuente) in [
        ('Inter', 'recursos/fuentes/Inter.ttf'),
        ('JetBrainsMono', 'recursos/fuentes/JetBrainsMono.ttf'),
      ]) {
        final bytes = File(fuente).readAsBytesSync();
        await (FontLoader(
          nombre,
        )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
      }
      final iconos = File(
        '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
      );
      if (iconos.existsSync()) {
        await (FontLoader('MaterialIcons')..addFont(
              Future.value(ByteData.sublistView(iconos.readAsBytesSync())),
            ))
            .load();
      }
      Future<void> captura(String nombre) async {
        await p.pumpAndSettle();
        final borde = p.renderObject<RenderRepaintBoundary>(
          find.byType(RepaintBoundary).first,
        );
        await p.runAsync(() async {
          final imagen = await borde.toImage();
          final datos = await imagen.toByteData(format: ui.ImageByteFormat.png);
          File('$salida/$nombre.png')
              .writeAsBytesSync(datos!.buffer.asUint8List());
        });
      }

      await p.enterText(
        campo,
        '# Plan\n\n${'Una línea larga que pasa al renglón siguiente. ' * 5}\n\n- uno\n- dos\n\nfin',
      );
      c.crearEspacio('Trabajo');
      c.cambiarIconoEspacio(c.espacioActivo, 'trabajo');
      c.cambiarEspacio(Espacio.idPrincipal);
      await captura('numeros');
      await p.tap(find.byKey(const Key('alternar-buscador')));
      await captura('buscador');
      await p.tap(find.byKey(const Key('alternar-buscador')));
      await p.pumpAndSettle();
      await p.tap(find.byKey(const Key('selector-espacio')));
      await captura('espacios');
      await p.tap(find.text('Cambiar icono'));
      await captura('iconos');
      await p.tap(find.text('Cancelar'));
      await p.pumpAndSettle();
      await p.tap(find.byTooltip('Opciones'));
      await p.pumpAndSettle();
      c.configurar('plugin_sincronizacion', true);
      c.configurar('exp_marca', true);
      await p.pumpAndSettle();
      await p.tap(find.byKey(const Key('opciones-exportacion')));
      await captura('exportacion');
    }
  });

  testWidgets('El icono del espacio se elige desde su selector', (p) async {
    final c = await preparar(p, tamano: const Size(390, 844));
    await p.tap(find.byTooltip('Abrir bóveda'));
    await p.pumpAndSettle();
    await p.tap(find.byKey(const Key('selector-espacio')));
    await p.pumpAndSettle();
    await p.tap(find.text('Cambiar icono'));
    await p.pumpAndSettle();
    await p.tap(find.byKey(const ValueKey('icono-casa')));
    await p.pumpAndSettle();
    expect(c.espacios.single.icono, 'casa');
    expect(
      find.descendant(
        of: find.byKey(const Key('selector-espacio')),
        matching: find.byIcon(Icons.home_outlined),
      ),
      findsOneWidget,
    );
    expect(p.takeException(), isNull);
  });
}
