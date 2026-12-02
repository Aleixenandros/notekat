// ignore_for_file: deprecated_member_use
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/aplicacion_notekat.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';
import 'package:notekat/interfaz/componentes/apertura_rapida.dart';
import 'package:notekat/interfaz/ventana_escritorio.dart';

import 'soporte/repositorio_memoria.dart';

/// Desde el mínimo de la ventana y el móvil hasta una pantalla grande.
const tamanos = [
  Size(1600, 900),
  Size(1280, 480),
  Size(1100, 700),
  Size(1000, 480),
  Size(960, 600),
  Size(905, 480),
  Size(899, 480),
  Size(800, 480),
  Size(720, 480),
  Size(640, 480),
  Size(390, 844),
  Size(320, 568),
];

Future<void> cargarFuentes() async {
  for (final (nombre, ruta) in [
    ('Inter', 'recursos/fuentes/Inter.ttf'),
    ('JetBrainsMono', 'recursos/fuentes/JetBrainsMono.ttf'),
  ]) {
    final bytes = File(ruta).readAsBytesSync();
    await (FontLoader(
      nombre,
    )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await GestorIdiomas.instancia.cargar();
    await cargarFuentes();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('window_manager'),
          (llamada) async => false,
        );
  });
  tearDown(() {
    VentanaEscritorio.instancia.activa = false;
    GestorIdiomas.instancia.actual = 'es';
  });

  Future<ControladorBoveda> preparar(WidgetTester p, String idioma) async {
    GestorIdiomas.instancia.actual = idioma;
    final c = ControladorBoveda(RepositorioMemoria());
    await c.inicializar();
    addTearDown(c.dispose);
    c.configurar('idioma', idioma);
    c.configurar('plugin_sincronizacion', true);
    c.configurar('ancho_boveda', 480);
    c.configurar('numeros_linea', true);
    c.configurar('exp_marca', true);
    for (var i = 0; i < 12; i++) {
      c.anadirCarpeta('Carpeta con un nombre bastante largo $i');
    }
    c.anadirTarea('Una tarea con un título largo que ocupa varias líneas');
    final bienvenida = c.notaSeleccionada!.id;
    for (var i = 0; i < 6; i++) {
      c.crearNota(
        titulo: 'Una nota con un título larguísimo número $i',
        contenido:
            '| Columna uno | Columna dos | Columna tres | Columna cuatro |\n'
            '|---|---|---|---|\n| ${'celda ' * 8} | b | c | d |\n\n'
            '```\n${'codigo_sin_espacios_' * 12}\n```\n\n'
            '${'palabrasinespacios' * 12} #${'etiqueta' * 5}\n\n- [ ] Casilla',
      );
    }
    c.seleccionarNota(bienvenida);
    c.cambiarModoEditor(ModoEditor.leer);
    return c;
  }

  Future<List<String>> recorrer(
    WidgetTester p,
    String pantalla, {
    bool inverso = false,
  }) async {
    final errores = <String>[];
    final anterior = FlutterError.onError;
    for (final tamano in inverso ? tamanos.reversed : tamanos) {
      // La ventana de escritorio no baja de 640 px.
      if (VentanaEscritorio.instancia.activa && tamano.width < 640) continue;
      FlutterError.onError = (detalle) => errores.add(
        '$pantalla ${tamano.width.toInt()}x${tamano.height.toInt()}: '
        '${detalle.exceptionAsString().split('\n').first} '
        '${detalle.toString().split('\n').where((l) => l.contains('.dart:')).take(1).join()}',
      );
      p.view.physicalSize = tamano;
      await p.pump(const Duration(milliseconds: 400));
      await p.pump(const Duration(milliseconds: 400));
      FlutterError.onError = anterior;
    }
    return errores;
  }

  for (final idioma in ['es', 'de']) {
    for (final conVentana in [false, true]) {
      testWidgets('Nada se desborda al redimensionar: $idioma, '
          '${conVentana ? 'ventana propia' : 'sin ventana'}', (p) async {
        p.view.devicePixelRatio = 1;
        p.view.physicalSize = tamanos.first;
        addTearDown(p.view.reset);
        VentanaEscritorio.instancia.activa = conVentana;
        final c = await preparar(p, idioma);
        await p.pumpWidget(AplicacionNotekat(controller: c));
        await p.pumpAndSettle();
        final errores = <String>[];
        Future<void> en(String pantalla, [Future<void> Function()? ir]) async {
          p.view.physicalSize = tamanos.first;
          await p.pumpAndSettle();
          await ir?.call();
          await p.pumpAndSettle();
          errores.addAll(await recorrer(p, pantalla));
        }

        await en('leer');
        await en('tabla', () async => c.seleccionarNota(c.notas.last.id));
        await en('editar', () async => c.cambiarModoEditor(ModoEditor.editar));
        await en(
          'dividir',
          () async => c.cambiarModoEditor(ModoEditor.dividir),
        );
        // La paleta, buscando notas y buscando comandos.
        await en('paleta', () async {
          await p.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
          await p.sendKeyEvent(LogicalKeyboardKey.keyP);
          await p.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        });
        expect(find.byType(AperturaRapida), findsOneWidget);
        await en(
          'comandos',
          () => p.tap(find.byKey(const Key('alternar-comandos'))),
        );
        await p.sendKeyEvent(LogicalKeyboardKey.escape);
        await p.pumpAndSettle();
        expect(find.byType(AperturaRapida), findsNothing);
        await en('separado', () async => c.cambiarListado(enArbol: false));
        await en('etiquetas', () => p.tap(find.text(t('ETIQUETAS')).first));
        await en('seleccion', () async => c.marcarTodasVisibles());
        await en(
          'buscador',
          () => p.tap(find.byKey(const Key('alternar-buscador'))),
        );
        await en('papelera', () async => c.cambiarFiltro(FiltroNotas.papelera));
        await en('mapa', () async => c.mostrarMapa(true));
        c.mostrarMapa(false);
        for (final clave in ['Tareas', 'Opciones']) {
          await en(clave, () => p.tap(find.byTooltip(t(clave)).first));
        }
        for (final seccion in [
          'escritura',
          'idiomas',
          'boveda',
          'plugins',
          'exportacion',
          'acerca',
          'sincronizacion',
        ]) {
          await en(
            'opciones $seccion',
            () => p.tap(find.byKey(Key('opciones-$seccion'))),
          );
        }
        expect(errores, isEmpty, reason: errores.join('\n'));
      });
    }
  }

  testWidgets('El pie de la columna y el mapa quedan siempre a la vista', (
    p,
  ) async {
    p.view.devicePixelRatio = 1;
    p.view.physicalSize = tamanos.first;
    addTearDown(p.view.reset);
    final c = await preparar(p, 'es');
    await p.pumpWidget(AplicacionNotekat(controller: c));
    for (final tamano in tamanos.where((t) => t.width >= 900)) {
      p.view.physicalSize = tamano;
      await p.pumpAndSettle();
      final zona = Offset.zero & tamano;
      for (final pie in [
        find.byKey(const Key('pie-sincronizacion')),
        find.byKey(const Key('filtro-papelera')),
      ]) {
        final rect = p.getRect(pie);
        expect(zona.contains(rect.topLeft), isTrue, reason: '$tamano');
        expect(rect.bottom, lessThanOrEqualTo(tamano.height));
      }
    }
    c.mostrarMapa(true);
    await p.pumpAndSettle();
    for (final tamano in [...tamanos, ...tamanos.reversed]) {
      p.view.physicalSize = tamano;
      await p.pumpAndSettle();
      final visor = p.getRect(find.byType(InteractiveViewer)).inflate(1);
      for (final nota in c.notasActivas) {
        final nodo = p.getRect(
          find.descendant(
            of: find.byType(InteractiveViewer),
            matching: find.text(nota.titulo),
          ),
        );
        expect(
          visor.contains(nodo.topLeft) && visor.contains(nodo.bottomRight),
          isTrue,
          reason: '$tamano: ${nota.titulo} $nodo fuera de $visor',
        );
      }
    }
  });

  testWidgets('Las tablas no parten palabras y el código no se recorta', (
    p,
  ) async {
    p.view.devicePixelRatio = 1;
    p.view.physicalSize = tamanos.first;
    addTearDown(p.view.reset);
    final c = await preparar(p, 'es');
    c.crearNota(
      titulo: 'Tabla',
      contenido:
          '| Columna uno | Columna dos | Columna tres | Columna cuatro |\n'
          '|---|---|---|---|\n| texto bastante largo | b | c | d |\n\n'
          '> | Cita | Tabla |\n> |---|---|\n> | celda | otra |\n\n'
          '```\n${'linea_larga ' * 30}\n```\n\n- [ ] Una\n- [ ] Dos',
    );
    c.cambiarModoEditor(ModoEditor.leer);
    await p.pumpWidget(AplicacionNotekat(controller: c));
    for (final tamano in tamanos) {
      p.view.physicalSize = tamano;
      await p.pumpAndSettle();
      for (final celda
          in find
              .descendant(
                of: find.byType(Table),
                matching: find.byType(RichText),
              )
              .evaluate()) {
        final caja = celda.renderObject! as RenderBox;
        expect(
          caja.size.width,
          greaterThanOrEqualTo(caja.getMinIntrinsicWidth(double.infinity)),
          reason: '$tamano',
        );
      }
      final codigo = p.getRect(
        find.textContaining('linea_larga', findRichText: true).first,
      );
      expect(codigo.right, lessThanOrEqualTo(tamano.width));
    }
    // Las casillas siguen correspondiendo a su línea tras redimensionar.
    await p.ensureVisible(find.byIcon(Icons.check_box_outline_blank).last);
    await p.pumpAndSettle();
    await p.tap(find.byIcon(Icons.check_box_outline_blank).last);
    await p.pumpAndSettle();
    expect(c.notaSeleccionada!.contenido, contains('- [ ] Una\n- [x] Dos'));
  });
}
