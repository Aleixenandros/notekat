// ignore_for_file: deprecated_member_use
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/aplicacion_notekat.dart';
import 'package:notekat/dominio/espacio.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';
import 'package:notekat/interfaz/componentes/lectura_markdown.dart';
import 'package:notekat/interfaz/componentes/numeros_linea.dart';
import 'package:notekat/interfaz/modulos/panel_opciones.dart';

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

  testWidgets(
    'Soltar archivos en la columna importa notas y adjunta el resto',
    (p) async {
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
        for (var i = 0; i < 40 && c.todasLasNotas.length < antes + 3; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 25));
        }
      });
      await p.pumpAndSettle();
      expect(find.byKey(const Key('zona-soltar')), findsNothing);
      expect(c.todasLasNotas.length, antes + 3);
      final nueva = c.todasLasNotas.firstWhere((n) => n.titulo == 'Idea ñ');
      expect(nueva.contenido, '# Hola');
      // Lo que no es una nota entra adjunto en una nota nueva, que se abre.
      final foto = c.todasLasNotas.firstWhere((n) => n.titulo == 'foto');
      final adjunto = c.adjuntos.singleWhere((a) => a.nombre == 'foto.png');
      expect(foto.contenido, '${adjunto.markdown}\n');
      expect(c.notaSeleccionada?.id, foto.id);

      // Fuera de la columna no se importa.
      await soltar(p, 'entered', [1200.0, 400.0]);
      await soltar(p, 'updated', [1200.0, 400.0]);
      await p.runAsync(() async {
        await soltar(p, 'performOperation', rutas);
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await p.pumpAndSettle();
      expect(c.todasLasNotas.length, antes + 3);
      expect(p.takeException(), isNull);
    },
  );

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
    // A media nota se numera igual que contando desde el principio.
    final larga = p.allRenderObjects.whereType<RenderEditable>().firstWhere(
      (e) => e.plainText.startsWith('x\n'),
    );
    final todas = lineasTexto(larga, desde: 0, hasta: 1e9).toList();
    expect(todas.length, 1201);
    final centro = todas[600].centro;
    final enMedio = lineasTexto(
      larga,
      desde: centro - 100,
      hasta: centro + 100,
    ).toList();
    for (final linea in enMedio) {
      expect(linea, todas[linea.numero - 1]);
    }
    final numeros = enMedio.map((l) => l.numero).toList();
    expect(numeros, [for (var i = 0; i < numeros.length; i++) numeros[0] + i]);
    expect(
      numeros,
      containsAll([
        for (final l in todas)
          if (l.centro >= centro - 90 && l.centro <= centro + 90) l.numero,
      ]),
    );
    expect(numeros.length, lessThan(15));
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
      c.cambiarModoEditor(ModoEditor.dividir);
      await captura('dividir');
      c.cambiarModoEditor(ModoEditor.editar);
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

  testWidgets('En la vista dividida, una mitad acompaña a la otra', (p) async {
    final c = await preparar(p);
    c.crearNota(titulo: 'Larga');
    c.cambiarModoEditor(ModoEditor.dividir);
    await p.pumpAndSettle();
    await p.enterText(
      find.byKey(const Key('markdown-editor')),
      [
        for (var i = 1; i <= 120; i++)
          '## Apartado $i\n\nTexto del apartado $i.\n',
      ].join('\n'),
    );
    await p.pumpAndSettle();
    ScrollPosition posicion(Finder dentro) =>
        Scrollable.of(p.element(dentro)).position;
    final edicion = posicion(find.byKey(const Key('markdown-editor')));
    final lectura = posicion(find.byType(CuerpoLectura));
    expect(edicion, isNot(same(lectura)));
    // Las dos mitades no miden lo mismo: se iguala lo recorrido.
    expect(
      (edicion.maxScrollExtent - lectura.maxScrollExtent).abs(),
      greaterThan(200),
    );

    edicion.jumpTo(0);
    await p.pump();
    expect(lectura.pixels, 0);
    edicion.jumpTo(edicion.maxScrollExtent / 2);
    await p.pump();
    expect(lectura.pixels, closeTo(lectura.maxScrollExtent / 2, 1));
    // Y al revés: quien se mueve es la lectura.
    lectura.jumpTo(lectura.maxScrollExtent);
    await p.pump();
    expect(edicion.pixels, closeTo(edicion.maxScrollExtent, 1));

    // Con la rueda sobre la lectura, el texto la sigue.
    final antes = edicion.pixels;
    final raton = TestPointer(1, PointerDeviceKind.mouse);
    final sobre = p.getRect(find.byType(CuerpoLectura)).topCenter;
    await p.sendEventToBinding(raton.hover(Offset(sobre.dx, 400)));
    await p.sendEventToBinding(raton.scroll(const Offset(0, -600)));
    await p.pumpAndSettle();
    expect(lectura.pixels, closeTo(lectura.maxScrollExtent - 600, 1));
    expect(edicion.pixels, lessThan(antes - 100));
    expect(
      edicion.pixels / edicion.maxScrollExtent,
      closeTo(lectura.pixels / lectura.maxScrollExtent, .01),
    );

    // A solas, cada vista se desplaza como siempre.
    c.cambiarModoEditor(ModoEditor.leer);
    await p.pumpAndSettle();
    final sola = posicion(find.byType(CuerpoLectura));
    sola.jumpTo(sola.maxScrollExtent / 3);
    await p.pump();
    c.cambiarModoEditor(ModoEditor.editar);
    await p.pumpAndSettle();
    final texto = posicion(find.byKey(const Key('markdown-editor')));
    texto.jumpTo(texto.maxScrollExtent);
    await p.pump();
    expect(p.takeException(), isNull);
  });

  testWidgets('Dividir alinea las dos mitades y respeta cada Intro', (p) async {
    final c = await preparar(p);
    final nota = c.crearNota(titulo: 'Acceso');
    c.cambiarModoEditor(ModoEditor.dividir);
    await p.pumpAndSettle();
    await p.enterText(
      find.byKey(const Key('markdown-editor')),
      'URL: https://ejemplo.es/panel\nUsuario: ana@ejemplo.es\nEquipo: norte\n',
    );
    await p.pumpAndSettle();
    final lectura = find.byType(CuerpoLectura);
    // El título va una vez, en la cabecera común (DIS-02), y el texto de
    // las dos mitades empieza a la misma altura.
    expect(
      find.descendant(
        of: find.byKey(const Key('herramientas-nota')),
        matching: find.text(nota.titulo),
      ),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate(
        (w) => w is Text && w.data == nota.titulo && w.style?.fontSize == 30,
      ),
      findsNothing,
    );
    expect(
      p.getTopLeft(lectura).dy,
      closeTo(p.getTopLeft(find.byKey(const Key('markdown-editor'))).dy, 1),
    );
    final texto = p
        .widgetList<RichText>(
          find.descendant(of: lectura, matching: find.byType(RichText)),
        )
        .map((t) => t.text.toPlainText())
        .join('|');
    expect(
      texto.trim(),
      'URL: https://ejemplo.es/panel\nUsuario: ana@ejemplo.es\nEquipo: norte',
    );
    expect(p.takeException(), isNull);
  });

  testWidgets(
    'El menú del texto aplica formatos a la selección',
    (p) async {
      final c = await preparar(p);
      final nota = c.crearNota(titulo: 'Formato');
      c.cambiarModoEditor(ModoEditor.editar);
      await p.pumpAndSettle();
      final campo = find.byKey(const Key('markdown-editor'));
      await p.enterText(campo, 'una idea\notra');
      await p.pumpAndSettle();
      final texto = p.widget<TextField>(campo).controller!;

      Future<void> elegir(String formato) async {
        // La selección asignada llega al campo en el siguiente fotograma.
        await p.pump();
        // Sobre lo seleccionado: en macOS, fuera se elige otra palabra.
        final zona = p
            .state<EditableTextState>(
              find.descendant(of: campo, matching: find.byType(EditableText)),
            )
            .renderEditable;
        final caja = zona.getBoxesForSelection(texto.selection).first.toRect();
        await p.tapAt(
          zona.localToGlobal(caja.center),
          buttons: kSecondaryButton,
          kind: PointerDeviceKind.mouse,
        );
        await p.pumpAndSettle();
        expect(find.text('Copiar'), findsOneWidget);
        final salida = Platform.environment['NOTEKAT_CAPTURAS'];
        if (salida != null) {
          final borde = p.renderObject<RenderRepaintBoundary>(
            find.byType(RepaintBoundary).first,
          );
          await p.runAsync(() async {
            final imagen = await borde.toImage();
            final datos = await imagen.toByteData(
              format: ui.ImageByteFormat.png,
            );
            File('$salida/menu_${defaultTargetPlatform.name}.png')
                .writeAsBytesSync(datos!.buffer.asUint8List());
          });
        }
        await p.tap(find.byKey(ValueKey('menu-$formato')));
        await p.pumpAndSettle();
        expect(find.byKey(ValueKey('menu-$formato')), findsNothing);
      }

      texto.selection = const TextSelection(baseOffset: 4, extentOffset: 8);
      await elegir('Tachado');
      expect(texto.text, 'una ~~idea~~\notra');
      expect(texto.selection.textInside(texto.text), 'idea');
      await elegir('Tachado');
      expect(texto.text, 'una idea\notra');
      await elegir('Negrita');
      expect(texto.text, 'una **idea**\notra');
      texto.selection = TextSelection(
        baseOffset: 0,
        extentOffset: texto.text.length,
      );
      await elegir('Lista');
      expect(texto.text, '- una **idea**\n- otra');
      expect(c.notaPorId(nota.id)!.contenido, texto.text);

      // En la papelera solo se puede copiar.
      c.enviarPapelera(nota.id);
      c.cambiarFiltro(FiltroNotas.papelera);
      c.seleccionarNota(nota.id);
      await p.pumpAndSettle();
      if (campo.evaluate().isNotEmpty) {
        await p.tapAt(
          p.getTopLeft(campo) + const Offset(20, 12),
          buttons: kSecondaryButton,
          kind: PointerDeviceKind.mouse,
        );
        await p.pumpAndSettle();
        expect(find.byKey(const ValueKey('menu-Negrita')), findsNothing);
      }
      expect(p.takeException(), isNull);
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.linux,
      TargetPlatform.windows,
      TargetPlatform.macOS,
    }),
  );

  testWidgets('El botón Atrás vuelve a las notas antes de salir', (p) async {
    final c = await preparar(p, tamano: const Size(390, 844));
    final salidas = <MethodCall>[];
    p.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (llamada) async {
        if (llamada.method == 'SystemNavigator.pop') salidas.add(llamada);
        return null;
      },
    );
    addTearDown(
      () => p.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    Future<void> atras() async {
      await p.binding.handlePopRoute();
      await p.pumpAndSettle();
    }

    await p.tap(find.byTooltip('Abrir bóveda'));
    await p.pumpAndSettle();
    await atras();
    expect(find.byKey(const Key('selector-espacio')), findsNothing);
    expect(salidas, isEmpty);

    Future<void> opciones() async {
      await p.tap(find.byType(PopupMenuButton<String>).first);
      await p.pumpAndSettle();
      await p.tap(find.text('Opciones').last);
      await p.pumpAndSettle();
      expect(find.byType(PanelOpciones), findsOneWidget);
    }

    await opciones();
    await atras();
    expect(find.byType(PanelOpciones), findsNothing);
    expect(salidas, isEmpty);

    // Con el menú lateral abierto sobre Opciones, primero se cierra el menú.
    await opciones();
    p.state<ScaffoldState>(find.byType(Scaffold).first).openDrawer();
    await p.pumpAndSettle();
    await atras();
    expect(find.byKey(const Key('selector-espacio')), findsNothing);
    expect(find.byType(PanelOpciones), findsOneWidget);
    await atras();

    c.mostrarMapa(true);
    await p.pumpAndSettle();
    await atras();
    expect(c.mapaVisible, isFalse);
    expect(salidas, isEmpty);

    await atras();
    expect(salidas, hasLength(1));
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
