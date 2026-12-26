// ignore_for_file: deprecated_member_use
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/aplicacion_notekat.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';

import 'soporte/repositorio_memoria.dart';

/// El teléfono: una sola cabecera, sin pie, y los botones flotando sobre la
/// nota.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await GestorIdiomas.instancia.cargar();
    if (Platform.environment['NOTEKAT_CAPTURAS'] == null) return;
    for (final (familia, ruta) in [
      ('Inter', 'recursos/fuentes/Inter.ttf'),
      ('JetBrainsMono', 'recursos/fuentes/JetBrainsMono.ttf'),
      ('MaterialIcons', '${Platform.environment['NOTEKAT_ICONOS']}'),
    ]) {
      final datos = File(ruta).readAsBytesSync();
      await (FontLoader(
        familia,
      )..addFont(Future.value(ByteData.sublistView(datos)))).load();
    }
  });

  const contenido =
      '# Obras del local\n\n'
      'Repasamos el presupuesto con la **carpintería** y queda pendiente la '
      'luz del escaparate.\n\n'
      '## Esta semana\n\n'
      '- [x] Pedir las muestras de suelo\n'
      '- [x] Medir la puerta de atrás\n'
      '- [ ] Llamar al electricista\n'
      '- [ ] Elegir el color de la fachada\n\n'
      '> La fachada, antes del día 15.\n\n'
      '## Presupuesto\n\n'
      '| Partida | Importe |\n| --- | ---: |\n| Suelo | 1.240 € |\n'
      '| Puerta | 380 € |\n\n'
      'Los números están en [[Cuentas de enero]], con lo que falta por '
      'pagar y las fechas de cada factura.\n\n'
      '## Ideas\n\n'
      '1. Un banco junto a la entrada\n2. Estantes hasta el techo\n'
      '3. Plantas en el escaparate\n\nFinal de la nota';

  final navegacion = find.byKey(const Key('capsula-movil'));
  final crear = find.byKey(const Key('movil-nueva'));

  Future<ControladorBoveda> preparar(
    WidgetTester p, {
    Size tamano = const Size(390, 844),
    String apariencia = 'claro',
  }) async {
    p.view.devicePixelRatio = 1;
    p.view.physicalSize = tamano;
    addTearDown(p.view.reset);
    GestorIdiomas.instancia.actual = 'es';
    final c = ControladorBoveda(RepositorioMemoria());
    addTearDown(c.dispose);
    await c.inicializar();
    c.configurar('apariencia', apariencia);
    c.crearNota(titulo: 'Cuentas de enero', contenido: 'Facturas');
    c.crearNota(titulo: 'Obras del local', contenido: contenido);
    await p.pumpWidget(
      RepaintBoundary(child: AplicacionNotekat(controller: c)),
    );
    await p.pumpAndSettle();
    return c;
  }

  Future<void> captura(WidgetTester p, String nombre) async {
    final salida = Platform.environment['NOTEKAT_CAPTURAS'];
    if (salida == null) return;
    final borde = p.renderObject<RenderRepaintBoundary>(
      find.byType(RepaintBoundary).first,
    );
    await p.runAsync(() async {
      final imagen = await borde.toImage(pixelRatio: 2);
      final datos = await imagen.toByteData(format: ui.ImageByteFormat.png);
      File('$salida/$nombre.png').writeAsBytesSync(datos!.buffer.asUint8List());
    });
  }

  testWidgets('El botón de crear despliega nota, nota de hoy y tarea', (
    p,
  ) async {
    final c = await preparar(p);
    final antes = c.todasLasNotas.length;
    await p.tap(crear);
    await p.pumpAndSettle();
    final boton = p.getRect(crear);
    for (final clave in ['nota', 'nota-de-hoy', 'tarea']) {
      final entrada = p.getRect(find.byKey(Key('crear-$clave')));
      expect(entrada.height, greaterThanOrEqualTo(48), reason: clave);
      expect(entrada.bottom, lessThanOrEqualTo(boton.top), reason: clave);
      expect(entrada.right, lessThanOrEqualTo(390), reason: clave);
    }
    // Otro toque lo cierra sin crear nada.
    await p.tap(crear);
    await p.pumpAndSettle();
    expect(find.byKey(const Key('crear-nota')), findsNothing);
    expect(c.todasLasNotas.length, antes);

    await p.tap(crear);
    await p.pumpAndSettle();
    await p.tap(find.byKey(const Key('crear-nota-de-hoy')));
    await p.pumpAndSettle();
    expect(c.todasLasNotas.length, antes + 1);
    expect(p.takeException(), isNull);
  });

  testWidgets('Mantenerlo pulsado crea la nota sin pasar por el menú', (
    p,
  ) async {
    final c = await preparar(p);
    final antes = c.todasLasNotas.length;
    await p.longPress(crear);
    await p.pumpAndSettle();
    expect(c.todasLasNotas.length, antes + 1);
    expect(find.byKey(const Key('crear-nota')), findsNothing);
    expect(p.takeException(), isNull);
  });

  testWidgets('El final de la nota se puede leer por encima de los botones', (
    p,
  ) async {
    final c = await preparar(p, tamano: const Size(360, 640));
    c.cambiarModoEditor(ModoEditor.leer);
    await p.pumpAndSettle();
    final ultima = find.text('Final de la nota', findRichText: true);
    final desplazable = Scrollable.of(p.element(ultima.last)).position;
    desplazable.jumpTo(desplazable.maxScrollExtent);
    await p.pumpAndSettle();
    expect(
      p.getRect(ultima.last).bottom,
      lessThanOrEqualTo(p.getRect(crear).top),
    );

    c.cambiarModoEditor(ModoEditor.editar);
    await p.pumpAndSettle();
    final campo = find.byKey(const Key('markdown-editor'));
    final edicion = Scrollable.of(p.element(campo)).position;
    edicion.jumpTo(edicion.maxScrollExtent);
    await p.pumpAndSettle();
    expect(p.getRect(campo).bottom, lessThanOrEqualTo(p.getRect(crear).top));
    expect(p.takeException(), isNull);
  });

  testWidgets('Una sola cabecera, sin pie, y lo demás en el menú de la nota', (
    p,
  ) async {
    final c = await preparar(p);
    expect(find.byKey(const Key('herramientas-nota')), findsNothing);
    expect(find.text('Markdown'), findsNothing);
    final cabecera = p.getRect(find.byKey(const Key('cabecera-espacio')));
    final conmutador = c.modoEditor == ModoEditor.leer ? 'editar' : 'leer';
    for (final boton in [
      find.byTooltip('Abrir bóveda'),
      find.byKey(ValueKey('modo-$conmutador')),
      find.byTooltip('Opciones de la nota'),
    ]) {
      final rect = p.getRect(boton);
      expect(cabecera.expandToInclude(rect), cabecera);
      expect(rect.width, greaterThanOrEqualTo(44));
    }
    await p.tap(find.byTooltip('Opciones de la nota'));
    await p.pumpAndSettle();
    for (final clave in [
      'buscar-en-nota-menu',
      'adjuntos-menu',
      'detalles-menu',
      'concentracion-menu',
    ]) {
      expect(find.byKey(Key(clave)), findsOneWidget, reason: clave);
    }
    await p.ensureVisible(find.byKey(const Key('concentracion-menu')));
    await p.pumpAndSettle();
    await p.tap(find.byKey(const Key('concentracion-menu')));
    await p.pumpAndSettle();
    expect(navegacion, findsNothing);
    expect(crear, findsNothing);
    expect(find.byKey(const Key('salir-concentracion')), findsOneWidget);
    expect(p.takeException(), isNull);
  });

  testWidgets('El mapa y los módulos terminan antes de los botones', (p) async {
    final c = await preparar(p);
    c.mostrarMapa(true);
    await p.pumpAndSettle();
    expect(crear, findsOneWidget);
    expect(find.byTooltip('Opciones de la nota'), findsNothing);
    await p.tap(find.byKey(const Key('movil-mapa')));
    await p.pumpAndSettle();
    expect(c.mapaVisible, isFalse);
    expect(find.byTooltip('Opciones de la nota'), findsOneWidget);
    expect(p.takeException(), isNull);
  });

  testWidgets('Las pestañas se ven en tarjetas: se eligen, se ordenan y se '
      'cierran', (p) async {
    final c = await preparar(p);
    List<String> titulos() => [for (final n in c.notasAbiertas) n.titulo];
    Finder tarjeta(String titulo) => find.byKey(
      ValueKey(
        'pestana-${c.notasAbiertas.firstWhere((n) => n.titulo == titulo).id}',
      ),
    );
    expect(titulos(), [
      'Bienvenido a Notekat',
      'Cuentas de enero',
      'Obras del local',
    ]);
    await p.tap(find.byKey(const Key('movil-pestanas')));
    await p.pumpAndSettle();
    final gesto = await p.startGesture(p.getCenter(tarjeta('Obras del local')));
    await p.pump(kLongPressTimeout + const Duration(milliseconds: 100));
    await gesto.moveTo(p.getCenter(tarjeta('Bienvenido a Notekat')));
    await p.pump();
    await gesto.up();
    await p.pumpAndSettle();
    expect(titulos(), [
      'Obras del local',
      'Bienvenido a Notekat',
      'Cuentas de enero',
    ]);
    await p.tap(find.byTooltip('Cerrar Bienvenido a Notekat'));
    await p.pumpAndSettle();
    expect(titulos(), ['Obras del local', 'Cuentas de enero']);
    await p.tap(tarjeta('Cuentas de enero'));
    await p.pumpAndSettle();
    expect(c.notaSeleccionada!.titulo, 'Cuentas de enero');
    expect(find.byType(BottomSheet), findsNothing);

    // Sin ninguna abierta, la hoja no se queda vacía.
    await p.tap(find.byKey(const Key('movil-pestanas')));
    await p.pumpAndSettle();
    for (final titulo in ['Obras del local', 'Cuentas de enero']) {
      await p.tap(find.byTooltip('Cerrar $titulo'));
      await p.pumpAndSettle();
    }
    expect(find.byType(BottomSheet), findsNothing);
    expect(p.takeException(), isNull);
  });

  testWidgets('Deslizar sobre la cápsula cambia de pestaña', (p) async {
    final c = await preparar(p);
    expect(c.notaSeleccionada!.titulo, 'Obras del local');
    await p.fling(navegacion, const Offset(120, 0), 900);
    await p.pumpAndSettle();
    expect(c.notaSeleccionada!.titulo, 'Cuentas de enero');
    await p.fling(navegacion, const Offset(-120, 0), 900);
    await p.pumpAndSettle();
    expect(c.notaSeleccionada!.titulo, 'Obras del local');
    expect(p.takeException(), isNull);
  });

  testWidgets('Los botones de abajo y los de formato se eligen en Opciones', (
    p,
  ) async {
    final c = await preparar(p);
    c.configurar('botones_telefono', ['hoy', 'buscar', 'no-existe']);
    c.configurar('botones_formato', ['Cita', 'Negrita']);
    c.cambiarModoEditor(ModoEditor.editar);
    await p.pumpAndSettle();
    expect(find.byKey(const Key('movil-mapa')), findsNothing);
    expect(
      p.getRect(find.byKey(const Key('movil-hoy'))).left,
      lessThan(p.getRect(find.byKey(const Key('movil-buscar'))).left),
    );
    final cita = find.byKey(const ValueKey('formato-Cita'));
    final negrita = find.byKey(const ValueKey('formato-Negrita'));
    expect(p.getRect(cita).left, lessThan(p.getRect(negrita).left));
    expect(find.byKey(const ValueKey('formato-Lista')), findsNothing);

    await p.tap(find.byKey(const Key('movil-modulos')));
    await p.pumpAndSettle();
    await p.tap(find.text('Opciones'));
    await p.pumpAndSettle();
    final entrada = find.byKey(const Key('elegir-botones-telefono'));
    await p.scrollUntilVisible(
      entrada,
      200,
      scrollable: find
          .descendant(
            of: find.byKey(const ValueKey('contenido-apariencia')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await p.pumpAndSettle();
    await p.tap(entrada);
    await p.pumpAndSettle();
    await p.tap(find.byKey(const ValueKey('boton-hoy')));
    await p.pumpAndSettle();
    await p.tap(find.byKey(const ValueKey('boton-tareas')));
    await p.pumpAndSettle();
    await p.tap(find.text('Aplicar'));
    await p.pumpAndSettle();
    expect(c.preferencias['botones_telefono'], ['buscar', 'tareas']);
    expect(find.byKey(const Key('movil-tareas')), findsOneWidget);
    expect(p.takeException(), isNull);
  });

  testWidgets('En el escritorio no hay botones flotantes', (p) async {
    await preparar(p, tamano: const Size(1280, 800));
    expect(navegacion, findsNothing);
    expect(crear, findsNothing);
    expect(find.byKey(const Key('herramientas-nota')), findsOneWidget);
    expect(find.text('Markdown'), findsOneWidget);
  });

  for (final apariencia in ['claro', 'oscuro']) {
    testWidgets('Recorrido por el teléfono en $apariencia', (p) async {
      // Las pruebas dibujan las sombras como borde macizo.
      debugDisableShadows = false;
      final c = await preparar(p, apariencia: apariencia);
      c.cambiarModoEditor(ModoEditor.leer);
      await p.pumpAndSettle();
      await captura(p, '$apariencia-1-leer');
      await p.tap(crear);
      await p.pumpAndSettle();
      await captura(p, '$apariencia-2-crear');
      await p.tap(crear);
      await p.pumpAndSettle();
      c.cambiarModoEditor(ModoEditor.editar);
      await p.pumpAndSettle();
      await captura(p, '$apariencia-3-editar');
      await p.showKeyboard(find.byKey(const Key('markdown-editor')));
      p.view.viewInsets = const FakeViewPadding(bottom: 300);
      await p.pumpAndSettle();
      expect(crear, findsNothing);
      expect(navegacion, findsNothing);
      await captura(p, '$apariencia-4-teclado');
      await p.tap(find.byKey(const Key('formato-mas')));
      p.view.resetViewInsets();
      await p.pumpAndSettle();
      await captura(p, '$apariencia-9-formato');
      await p.binding.handlePopRoute();
      FocusManager.instance.primaryFocus?.unfocus();
      await p.pumpAndSettle();
      await p.tap(find.byTooltip('Opciones de la nota'));
      await p.pumpAndSettle();
      await captura(p, '$apariencia-5-opciones');
      await p.sendKeyEvent(LogicalKeyboardKey.escape);
      await p.pumpAndSettle();
      await p.tap(find.byKey(const Key('movil-pestanas')));
      await p.pumpAndSettle();
      await captura(p, '$apariencia-6-pestanas');
      Navigator.of(p.element(find.byType(BottomSheet))).pop();
      await p.pumpAndSettle();
      await p.tap(find.byKey(const Key('movil-modulos')));
      await p.pumpAndSettle();
      await captura(p, '$apariencia-7-modulos');
      await p.tapAt(const Offset(200, 60));
      await p.pumpAndSettle();
      c.mostrarMapa(true);
      await p.pumpAndSettle();
      await captura(p, '$apariencia-8-mapa');
      debugDisableShadows = true;
      expect(p.takeException(), isNull);
    });
  }
}
