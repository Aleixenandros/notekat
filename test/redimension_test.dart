// ignore_for_file: deprecated_member_use
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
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

/// Lo que se ve dentro de un botón: su icono o, en las pestañas, su número.
final _dibujo = find.byWidgetPredicate(
  (widget) => widget is Icon || widget is Text,
);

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

  // AUD-46: un teléfono con el texto del sistema ampliado, con el teclado
  // guardado y en pantalla.
  final navegacion = [
    (const Key('movil-buscar'), 'Buscar notas'),
    (const Key('movil-pestanas'), 'Ver pestañas'),
    (const Key('movil-mapa'), 'Mapa de ideas'),
    (const Key('movil-modulos'), 'Módulos'),
    (const Key('movil-nueva'), 'Crear'),
  ];
  for (final idioma in ['es', 'de']) {
    for (final ancho in [320.0, 360.0, 390.0]) {
      testWidgets('La navegación móvil se ajusta al texto ampliado: $idioma, '
          '${ancho.toInt()} px', (p) async {
        const alto = 640.0;
        const teclado = 280.0;
        p.view.devicePixelRatio = 1;
        p.view.physicalSize = Size(ancho, alto);
        addTearDown(p.view.reset);
        addTearDown(p.platformDispatcher.clearAllTestValues);
        final semantica = p.ensureSemantics();
        final c = await preparar(p, idioma);
        await p.pumpWidget(AplicacionNotekat(controller: c));
        await p.pumpAndSettle();

        final errores = <String>[];
        Future<void> asentar(String donde) async {
          final anterior = FlutterError.onError;
          FlutterError.onError = (detalle) => errores.add(
            '$donde: ${detalle.exceptionAsString().split('\n').first} '
            '${detalle.toString().split('\n').where((l) => l.contains('.dart:')).take(1).join()}',
          );
          await p.pumpAndSettle();
          FlutterError.onError = anterior;
        }

        /// La barra entera cabe sobre el teclado, sus cinco destinos se
        /// pueden tocar sin pisarse y cada uno dice lo que es.
        void comprobarBarra(String donde, {required bool conTeclado}) {
          final zona = Rect.fromLTWH(
            0,
            0,
            ancho,
            alto - (conTeclado ? teclado : 0),
          );
          Rect? previo;
          for (final (clave, nombre) in navegacion) {
            final boton = find.byKey(clave);
            expect(boton, findsOneWidget, reason: '$donde: $nombre');
            final rect = p.getRect(boton);
            expect(
              rect.width,
              greaterThanOrEqualTo(48),
              reason: '$donde: $nombre',
            );
            expect(
              rect.height,
              greaterThanOrEqualTo(48),
              reason: '$donde: $nombre',
            );
            expect(
              zona.expandToInclude(rect),
              zona,
              reason: '$donde: $nombre $rect fuera de $zona',
            );
            if (previo != null) {
              expect(
                rect.left,
                greaterThanOrEqualTo(previo.right),
                reason: '$donde: $nombre',
              );
            }
            previo = rect;
            // El menú de módulos y el de crear llevan su botón dentro.
            final interior = find.descendant(
              of: boton,
              matching: find.bySubtype<InkResponse>(),
            );
            final datos = p
                .getSemantics(find.descendant(of: interior, matching: _dibujo))
                .getSemanticsData();
            expect(
              [datos.label, datos.tooltip],
              contains(t(nombre)),
              reason: '$donde: $nombre',
            );
            expect(
              datos.flagsCollection.isButton,
              isTrue,
              reason: '$donde: $nombre',
            );
            expect(
              datos.hasAction(SemanticsAction.tap),
              isTrue,
              reason: '$donde: $nombre',
            );
          }
        }

        for (final escala in [1.0, 1.5, 2.0]) {
          p.platformDispatcher.textScaleFactorTestValue = escala;
          for (final conTeclado in [false, true]) {
            final donde =
                '${(escala * 100).toInt()} %, '
                '${conTeclado ? 'con teclado' : 'sin teclado'}';
            p.view.viewInsets = FakeViewPadding(
              bottom: conTeclado ? teclado : 0,
            );
            c.cambiarModoEditor(ModoEditor.leer);
            await asentar('$donde, leer');
            comprobarBarra('$donde, leer', conTeclado: conTeclado);
            c.cambiarModoEditor(ModoEditor.editar);
            await asentar('$donde, editar');
            // Al escribir con el teclado en pantalla la navegación se
            // aparta (DIS-03); sin él, sigue en su sitio.
            if (conTeclado) {
              expect(
                find.byKey(navegacion.first.$1),
                findsNothing,
                reason: donde,
              );
            } else {
              comprobarBarra('$donde, editar', conTeclado: false);
            }
          }
        }
        p.view.resetViewInsets();
        c.cambiarModoEditor(ModoEditor.leer);
        await asentar('vuelta');
        expect(errores, isEmpty, reason: errores.join('\n'));

        // Con el texto al 200 %, el tabulador recorre la barra en orden,
        // sin saltar al contenido, y la tecla Intro activa el destino.
        FocusNode foco(Key clave) => Focus.of(
          p.element(
            find.descendant(of: find.byKey(clave), matching: _dibujo).first,
          ),
        );
        foco(navegacion.first.$1).requestFocus();
        await p.pump();
        for (final (clave, nombre) in navegacion.skip(1)) {
          await p.sendKeyEvent(LogicalKeyboardKey.tab);
          await p.pump();
          expect(
            FocusManager.instance.primaryFocus,
            foco(clave),
            reason: nombre,
          );
        }
        // El último es crear: Intro despliega lo que se puede crear, entero
        // en la pantalla.
        final notas = c.todasLasNotas.length;
        await p.sendKeyEvent(LogicalKeyboardKey.enter);
        await asentar('crear');
        const pantalla = Rect.fromLTWH(0, 0, 0, alto);
        for (final clave in ['nota', 'nota-de-hoy', 'tarea']) {
          final entrada = p.getRect(find.byKey(Key('crear-$clave')));
          expect(entrada.height, greaterThanOrEqualTo(48), reason: clave);
          expect(entrada.left, greaterThanOrEqualTo(0), reason: clave);
          expect(entrada.right, lessThanOrEqualTo(ancho), reason: clave);
          expect(entrada.top, greaterThanOrEqualTo(pantalla.top));
          expect(entrada.bottom, lessThanOrEqualTo(pantalla.bottom));
        }
        await p.tap(find.byKey(const Key('crear-nota')));
        await asentar('nota nueva');
        expect(c.todasLasNotas.length, notas + 1);
        expect(errores, isEmpty, reason: errores.join('\n'));
        semantica.dispose();
      }, variant: TargetPlatformVariant.only(TargetPlatform.android));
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
