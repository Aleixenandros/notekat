// ignore_for_file: deprecated_member_use
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/aplicacion_notekat.dart';
import 'package:notekat/dominio/boveda.dart';
import 'package:notekat/dominio/espacio.dart';
import 'package:notekat/dominio/nota.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';
import 'package:notekat/interfaz/componentes/pestanas_notas.dart';
import 'package:notekat/interfaz/ventana_escritorio.dart';

import 'soporte/repositorio_memoria.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GestorIdiomas.instancia.cargar());

  const titulos = {'a': 'Alfa', 'b': 'Beta', 'c': 'Gamma', 'd': 'Delta'};

  List<Nota> notas() => [
    for (final MapEntry(key: id, value: titulo) in titulos.entries)
      Nota(
        id: id,
        titulo: titulo,
        contenido: 'Texto de $titulo',
        creadaEl: DateTime(2026),
        modificadaEl: DateTime(2026),
      ),
  ];

  Future<ControladorBoveda> abrir({int cuantas = 3}) async {
    final repositorio = RepositorioMemoria()
      ..guardada = Boveda(
        notas: notas(),
        idSeleccionada: 'a',
        preferencias: {'plugin_pestanas': true},
      );
    final c = ControladorBoveda(repositorio);
    await c.inicializar();
    for (final id in titulos.keys.take(cuantas)) {
      c.seleccionarNota(id);
    }
    return c;
  }

  Future<ControladorBoveda> preparar(
    WidgetTester p, {
    Size ventana = const Size(1280, 800),
    int cuantas = 3,
  }) async {
    p.view.devicePixelRatio = 1;
    p.view.physicalSize = ventana;
    addTearDown(p.view.reset);
    GestorIdiomas.instancia.actual = 'es';
    final c = await abrir(cuantas: cuantas);
    addTearDown(c.dispose);
    await p.pumpWidget(AplicacionNotekat(controller: c));
    await p.pumpAndSettle();
    return c;
  }

  List<String> orden(ControladorBoveda c) =>
      c.notasAbiertas.map((nota) => nota.id).toList();

  Finder pestana(String id) => find.byKey(ValueKey('pestana-$id'));

  /// De izquierda a derecha, como se ven.
  List<String> pintadas(WidgetTester p) =>
      titulos.keys.where((id) => pestana(id).evaluate().isNotEmpty).toList()
        ..sort(
          (x, y) => p
              .getTopLeft(pestana(x))
              .dx
              .compareTo(p.getTopLeft(pestana(y)).dx),
        );

  /// Arrastra la pestaña [id] hasta el centro de [sobre].
  Future<void> arrastrar(
    WidgetTester p,
    String id,
    String sobre, {
    PointerDeviceKind con = PointerDeviceKind.mouse,
    Duration espera = Duration.zero,
    VoidCallback? enElAire,
  }) async {
    final desde = p.getCenter(pestana(id));
    final hasta = p.getCenter(pestana(sobre));
    final gesto = await p.startGesture(desde, kind: con);
    if (espera > Duration.zero) await p.pump(espera);
    const pasos = 8;
    for (var i = 1; i <= pasos; i++) {
      await gesto.moveTo(Offset.lerp(desde, hasta, i / pasos)!);
      await p.pump(const Duration(milliseconds: 16));
    }
    // Un poco más allá del centro, para que no dependa de un punto de más.
    await gesto.moveBy(Offset(hasta.dx > desde.dx ? 30 : -30, 0));
    await p.pump(const Duration(milliseconds: 16));
    enElAire?.call();
    await gesto.up();
    await p.pumpAndSettle();
  }

  test('Mover una pestaña conserva las demás y la nota elegida', () async {
    final c = await abrir(cuantas: 4);
    addTearDown(c.dispose);
    expect(orden(c), ['a', 'b', 'c', 'd']);
    expect(c.notaSeleccionada!.id, 'd');
    var avisos = 0;
    c.addListener(() => avisos++);

    c.moverPestana(0, 2);
    expect(orden(c), ['b', 'c', 'a', 'd']);
    c.moverPestana(3, 0);
    expect(orden(c), ['d', 'b', 'c', 'a']);
    expect(c.notaSeleccionada!.id, 'd');
    expect(avisos, 2);

    // Un destino más allá del final es el final; lo demás no hace nada.
    c.moverPestana(0, 99);
    expect(orden(c), ['b', 'c', 'a', 'd']);
    c
      ..moverPestana(1, 1)
      ..moverPestana(-1, 0)
      ..moverPestana(4, 0);
    expect(orden(c), ['b', 'c', 'a', 'd']);
    expect(avisos, 3);

    // La nota que se abra después va al final, como siempre.
    c.cerrarPestana('c');
    c.seleccionarNota('c');
    expect(orden(c), ['b', 'a', 'd', 'c']);
  });

  test('Cada espacio conserva el orden de sus pestañas', () async {
    final c = await abrir();
    addTearDown(c.dispose);
    final principal = c.espacioActivo;
    c.moverPestana(2, 0);
    expect(orden(c), ['c', 'a', 'b']);

    expect(c.crearEspacio('Trabajo'), isNull);
    final trabajo = c.espacioActivo;
    final acta = c.crearNota(titulo: 'Acta').id;
    final plan = c.crearNota(titulo: 'Plan').id;
    c.moverPestana(1, 0);
    expect(orden(c), [plan, acta]);

    c.cambiarEspacio(principal);
    expect(orden(c), ['c', 'a', 'b']);
    c.cambiarEspacio(trabajo);
    expect(orden(c), [plan, acta]);
  });

  test(
    'Los grupos conservan su color, sus miembros y la orientación por espacio',
    () async {
      final c = await abrir();
      addTearDown(c.dispose);
      final principal = c.espacioActivo;
      expect(
        c.guardarGrupoPestanas(' Diseño ', ColorGrupo.coral, incluirNota: 'a'),
        isNull,
      );
      final grupo = c.gruposPestanas.single.id;
      expect(c.guardarGrupoPestanas('diseño', ColorGrupo.ambar), isNotNull);
      c.asignarGruposPestanas({'c': grupo, 'desconocida': grupo});
      expect(orden(c), ['b', 'a', 'c']);
      c.cerrarPestana('a');
      c.reabrirPestana();
      expect(c.grupoDePestana('a')?.id, grupo);
      expect(
        c.guardarGrupoPestanas('Bocetos', ColorGrupo.amatista, id: grupo),
        isNull,
      );
      c.orientarPestanas(vertical: true);
      c.crearEspacio('Personal');
      expect(c.gruposPestanas, isEmpty);
      expect(c.pestanasVerticales, isFalse);
      c.guardarGrupoPestanas('Vacío', ColorGrupo.ambar);
      await c.guardarPendientes();
      final otra = ControladorBoveda(c.repositorio);
      addTearDown(otra.dispose);
      await otra.inicializar();
      expect(otra.notaSeleccionada, isNull);
      expect(otra.gruposPestanas.single.nombre, 'Vacío');
      final personal = otra.espacioActivo;
      otra.cambiarEspacio(principal);
      expect(otra.pestanasVerticales, isTrue);
      expect(otra.gruposPestanas.single.nombre, 'Bocetos');
      expect(otra.gruposPestanas.single.color, ColorGrupo.amatista);
      expect(otra.grupoDePestana('a')?.id, grupo);
      expect(otra.notaSeleccionada?.id, 'a');
      otra.moverPestana(0, 1);
      expect(otra.grupoDePestana('b')?.id, grupo);
      otra.moverNotasAEspacio(['c'], personal);
      expect(otra.grupoDePestana('c'), isNull);
      final antes = orden(otra).toSet();
      otra.disolverGrupoPestanas(grupo);
      expect(orden(otra).toSet(), antes);
      expect(otra.grupoDePestana('a'), isNull);
    },
  );

  test('La sesión admite grupos dañados y asignaciones obsoletas', () async {
    final c = ControladorBoveda(
      RepositorioMemoria()
        ..guardada = Boveda(
          notas: notas(),
          idSeleccionada: 'a',
          preferencias: {
            'pestanas': {
              '': {
                'abiertas': ['a', 'b'],
                'grupos': [
                  null,
                  {'id': 'g', 'nombre': 'Grupo', 'color': 22},
                  {'id': 42},
                ],
                'asignaciones': {'a': 'g', 'b': 'inexistente', 'otra': 'g'},
              },
            },
          },
        ),
    );
    addTearDown(c.dispose);
    await c.inicializar();
    expect(c.errorLectura, isNull);
    expect(c.pestanasVerticales, isFalse);
    expect(c.grupoDePestana('a')!.color, ColorGrupo.zafiro);
    expect(c.grupoDePestana('b'), isNull);
    expect(c.grupoDePestana('otra'), isNull);
    expect(orden(c), ['b', 'a']);
  });

  testWidgets(
    'Organizar grupos desde el módulo y navegar en vertical en escritorio y móvil',
    (p) async {
      final c = await preparar(p);
      await p.tap(find.byTooltip('Pestañas'));
      await p.pumpAndSettle();
      await p.tap(find.text('Nuevo grupo'));
      await p.pumpAndSettle();
      await p.enterText(find.byType(TextField), 'Reuniones');
      await p.tap(find.byTooltip('Coral'));
      await p.tap(find.text('Guardar'));
      await p.pumpAndSettle();
      expect(c.gruposPestanas.single.color, ColorGrupo.coral);
      await p.ensureVisible(find.text('Elegir pestañas'));
      await p.tap(find.text('Elegir pestañas'));
      await p.pumpAndSettle();
      await p.tap(find.widgetWithText(CheckboxListTile, 'Alfa'));
      await p.tap(find.widgetWithText(CheckboxListTile, 'Beta'));
      await p.tap(find.text('Aplicar'));
      await p.pumpAndSettle();
      expect(c.grupoDePestana('b')!.nombre, 'Reuniones');
      await p.tap(find.text('Vertical'));
      await p.pumpAndSettle();
      await p.tap(find.widgetWithText(ListTile, 'Alfa'));
      await p.pumpAndSettle();
      expect(
        p.widget<PestanasNotas>(find.byType(PestanasNotas)).vertical,
        isTrue,
      );
      expect(
        p.getCenter(pestana('a')).dy,
        lessThan(p.getCenter(pestana('b')).dy),
      );
      await p.tap(pestana('b'));
      await p.pumpAndSettle();
      expect(c.notaSeleccionada?.id, 'b');
      p.view.physicalSize = const Size(390, 844);
      await p.pumpAndSettle();
      await p.tap(find.byTooltip('Ver pestañas'));
      await p.pumpAndSettle();
      await p.tap(pestana('c'));
      await p.pumpAndSettle();
      expect(c.notaSeleccionada?.id, 'c');
      expect(find.byType(BottomSheet), findsNothing);
      await p.tap(find.byTooltip('Módulos'));
      await p.pumpAndSettle();
      await p.tap(find.text('Pestañas'));
      await p.pumpAndSettle();
      await p.tap(find.text('Horizontal'));
      await p.pumpAndSettle();
      await p.tap(find.widgetWithText(ListTile, 'Gamma'));
      await p.pumpAndSettle();
      // En el teléfono las pestañas están tras su número; con más ancho, en
      // la cabecera.
      expect(find.byType(PestanasNotas), findsNothing);
      p.view.physicalSize = const Size(700, 844);
      await p.pumpAndSettle();
      expect(
        p.widget<PestanasNotas>(find.byType(PestanasNotas)).vertical,
        isFalse,
      );
      expect(p.takeException(), isNull);
    },
  );

  testWidgets('Con el ratón, una pestaña se arrastra a otro sitio', (p) async {
    const canal = MethodChannel('window_manager');
    final llamadas = <String>[];
    p.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, (
      llamada,
    ) async {
      llamadas.add(llamada.method);
      return false;
    });
    VentanaEscritorio.instancia.activa = true;
    addTearDown(() {
      VentanaEscritorio.instancia.activa = false;
      p.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, null);
    });

    final c = await preparar(p);
    expect(pintadas(p), ['a', 'b', 'c']);
    await arrastrar(
      p,
      'a',
      'c',
      // Mientras se lleva, la pestaña no saca la etiqueta de su título.
      enElAire: () => expect(
        p
            .widget<TooltipVisibility>(
              find
                  .ancestor(
                    of: pestana('a'),
                    matching: find.byType(TooltipVisibility),
                  )
                  .first,
            )
            .visible,
        isFalse,
      ),
    );
    expect(orden(c), ['b', 'c', 'a']);
    expect(pintadas(p), ['b', 'c', 'a']);
    expect(
      find.ancestor(of: pestana('a'), matching: find.byType(TooltipVisibility)),
      findsNothing,
    );
    await arrastrar(p, 'c', 'b');
    expect(orden(c), ['c', 'b', 'a']);
    expect(pintadas(p), ['c', 'b', 'a']);
    // Arrastrar una pestaña no mueve la ventana ni cambia de nota.
    expect(llamadas, isNot(contains('startDragging')));
    expect(c.notaSeleccionada!.id, 'c');

    // Sigue valiendo pulsar para elegir y el aspa para cerrar.
    await p.tap(pestana('b'));
    await p.pumpAndSettle();
    expect(c.notaSeleccionada!.id, 'b');
    await p.tap(find.byTooltip('Cerrar Alfa'));
    await p.pumpAndSettle();
    expect(orden(c), ['c', 'b']);
    expect(pintadas(p), ['c', 'b']);
    expect(p.takeException(), isNull);
  }, variant: TargetPlatformVariant.desktop());

  const tactiles = TargetPlatformVariant({
    TargetPlatform.android,
    TargetPlatform.iOS,
  });

  testWidgets('Con el dedo, un gesto rápido desplaza la fila', (p) async {
    final c = await preparar(p, ventana: const Size(600, 844), cuantas: 4);
    // En vertical, una tableta pequeña no tiene sitio para todas.
    c.seleccionarNota('a');
    await p.pumpAndSettle();
    final fila = p
        .widget<ReorderableListView>(find.byType(ReorderableListView))
        .scrollController!;
    expect(fila.offset, 0);
    await p.drag(pestana('a'), const Offset(-150, 0));
    await p.pumpAndSettle();
    expect(fila.offset, greaterThan(100));
    expect(orden(c), ['a', 'b', 'c', 'd']);
    expect(c.notaSeleccionada!.id, 'a');
    expect(p.takeException(), isNull);
  }, variant: tactiles);

  testWidgets('Con el dedo, la pestaña se levanta al mantenerla pulsada', (
    p,
  ) async {
    final c = await preparar(p, ventana: const Size(1024, 768));
    expect(pintadas(p), ['a', 'b', 'c']);
    // Sin esperar, el dedo no se lleva la pestaña.
    await arrastrar(p, 'a', 'c', con: PointerDeviceKind.touch);
    expect(orden(c), ['a', 'b', 'c']);

    await arrastrar(
      p,
      'a',
      'c',
      con: PointerDeviceKind.touch,
      espera: kLongPressTimeout + const Duration(milliseconds: 100),
    );
    expect(orden(c), ['b', 'c', 'a']);
    expect(pintadas(p), ['b', 'c', 'a']);
    expect(p.takeException(), isNull);
  }, variant: tactiles);

  testWidgets('Un arrastre que se queda sin soltar no deja la pestaña en el '
      'aire', (p) async {
    final c = await preparar(p);
    final desde = p.getCenter(pestana('a'));
    final gesto = await p.startGesture(desde, kind: PointerDeviceKind.mouse);
    for (var i = 1; i <= 6; i++) {
      await gesto.moveBy(const Offset(40, 0));
      await p.pump(const Duration(milliseconds: 16));
    }
    // La pestaña va en el aire, sobre las demás.
    expect(pestana('a'), findsOneWidget);
    expect(p.getCenter(pestana('a')).dx, greaterThan(desde.dx + 150));

    // En la web, si el navegador pierde el ratón, el final del arrastre no
    // llega nunca: lo siguiente que se ve es el puntero moviéndose suelto.
    p.binding.handlePointerEvent(
      const PointerHoverEvent(
        kind: PointerDeviceKind.mouse,
        position: Offset(900, 300),
      ),
    );
    await p.pumpAndSettle();
    expect(orden(c), ['a', 'b', 'c']);
    expect(pintadas(p), ['a', 'b', 'c']);
    expect(pestana('a'), findsOneWidget);
    expect(p.getCenter(pestana('a')), desde);
    await gesto.up();
    await p.pumpAndSettle();

    // Y se puede volver a arrastrar con normalidad.
    await arrastrar(p, 'a', 'b');
    expect(orden(c), ['b', 'a', 'c']);
    expect(pintadas(p), ['b', 'a', 'c']);
    expect(p.takeException(), isNull);
  }, variant: TargetPlatformVariant.desktop());

  testWidgets('Con una sola pestaña no hay nada que arrastrar', (p) async {
    final c = await preparar(p, cuantas: 1);
    expect(find.byType(ReorderableDragStartListener), findsNothing);
    final gesto = await p.startGesture(
      p.getCenter(pestana('a')),
      kind: PointerDeviceKind.mouse,
    );
    await gesto.moveBy(const Offset(120, 0));
    await p.pump();
    await gesto.up();
    await p.pumpAndSettle();
    expect(orden(c), ['a']);
    expect(find.byType(PestanasNotas), findsOneWidget);
    expect(p.takeException(), isNull);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  test('Las pestañas abiertas vuelven en la sesión siguiente', () async {
    final repositorio = RepositorioMemoria()
      ..guardada = Boveda(
        notas: notas(),
        idSeleccionada: 'a',
        preferencias: {'plugin_pestanas': true},
      );
    final c = ControladorBoveda(repositorio);
    addTearDown(c.dispose);
    await c.inicializar();
    for (final id in ['b', 'c', 'd']) {
      c.seleccionarNota(id);
    }
    c
      ..moverPestana(3, 0)
      ..seleccionarNota('b');
    expect(orden(c), ['d', 'a', 'b', 'c']);
    final principal = c.espacioActivo;
    expect(c.crearEspacio('Trabajo'), isNull);
    final trabajo = c.espacioActivo;
    final acta = c.crearNota(titulo: 'Acta').id;
    final plan = c.crearNota(titulo: 'Plan').id;
    c
      ..seleccionarNota(acta)
      ..cambiarEspacio(principal);
    await c.guardarPendientes();

    final otra = ControladorBoveda(repositorio);
    addTearDown(otra.dispose);
    await otra.inicializar();
    expect(otra.errorLectura, isNull);
    expect(otra.espacioActivo, principal);
    expect(orden(otra), ['d', 'a', 'b', 'c']);
    expect(otra.notaSeleccionada!.id, 'b');
    // Las de los demás espacios esperan en el suyo.
    otra.cambiarEspacio(trabajo);
    expect(orden(otra), [acta, plan]);
    expect(otra.notaSeleccionada!.id, acta);

    // Cerrar una pestaña también se recuerda.
    otra
      ..cambiarEspacio(principal)
      ..cerrarPestana('a');
    await otra.guardarPendientes();
    final tercera = ControladorBoveda(repositorio);
    addTearDown(tercera.dispose);
    await tercera.inicializar();
    expect(orden(tercera), ['d', 'b', 'c']);
    expect(tercera.notaSeleccionada!.id, 'b');
  });

  test('Una pestaña guardada que ya no existe no vuelve ni estorba', () async {
    Future<ControladorBoveda> con(Object? pestanas) async {
      final c = ControladorBoveda(
        RepositorioMemoria()
          ..guardada = Boveda(
            notas: notas(),
            idSeleccionada: 'b',
            preferencias: {'pestanas': pestanas},
          ),
      );
      addTearDown(c.dispose);
      await c.inicializar();
      expect(c.errorLectura, isNull);
      expect(c.notaSeleccionada!.id, 'b');
      return c;
    }

    // Notas borradas, repetidas, de un espacio que ya no está o datos que
    // no son lo que se espera: se abre lo que queda, y la nota elegida.
    final c = await con({
      Espacio.idPrincipal: {
        'abiertas': ['c', 'borrada', 'c', 7, 'a'],
        'seleccionada': 'borrada',
      },
      'espacio-borrado': {
        'abiertas': ['a'],
      },
      'otro': 'roto',
    });
    expect(orden(c), ['c', 'a', 'b']);
    expect(orden(await con('roto')), ['b']);
    expect(
      orden(
        await con({
          Espacio.idPrincipal: {'abiertas': 'roto'},
        }),
      ),
      ['b'],
    );
    expect(orden(await con(null)), ['b']);
  });

  test('Se cierran las demás pestañas o las de la derecha', () async {
    final c = await abrir(cuantas: 4);
    addTearDown(c.dispose);
    c.seleccionarNota('d');
    var avisos = 0;
    c.addListener(() => avisos++);

    // La nota a la vista sigue siéndolo si su pestaña queda abierta.
    c.seleccionarNota('a');
    c.cerrarPestanasALaDerecha('c');
    expect(orden(c), ['a', 'b', 'c']);
    expect(c.notaSeleccionada!.id, 'a');
    // Si se cierra, se queda a la vista la que se ha señalado.
    c.seleccionarNota('c');
    c.cerrarPestanasALaDerecha('b');
    expect(orden(c), ['a', 'b']);
    expect(c.notaSeleccionada!.id, 'b');
    avisos = 0;
    // A la derecha de la última no hay nada.
    c
      ..cerrarPestanasALaDerecha('b')
      ..cerrarPestanasALaDerecha('no-abierta');
    expect(avisos, 0);

    c.cerrarOtrasPestanas('a');
    expect(orden(c), ['a']);
    expect(c.notaSeleccionada!.id, 'a');
    expect(avisos, 1);
    c
      ..cerrarOtrasPestanas('a')
      ..cerrarOtrasPestanas('no-abierta');
    expect(orden(c), ['a']);
    expect(avisos, 1);
  });

  testWidgets('El botón central cierra la pestaña y el derecho abre su menú', (
    p,
  ) async {
    final c = await preparar(p, cuantas: 4);
    expect(c.notaSeleccionada!.id, 'd');

    Future<void> pulsar(String id, int boton) async {
      final gesto = await p.startGesture(
        p.getCenter(pestana(id)),
        kind: PointerDeviceKind.mouse,
        buttons: boton,
      );
      await gesto.up();
      await p.pumpAndSettle();
    }

    MenuItemButton entrada(String texto) =>
        p.widget<MenuItemButton>(find.widgetWithText(MenuItemButton, texto));

    // Como en un navegador: el botón central cierra sin elegir la pestaña.
    await pulsar('b', kMiddleMouseButton);
    expect(orden(c), ['a', 'c', 'd']);
    expect(pintadas(p), ['a', 'c', 'd']);
    expect(c.notaSeleccionada!.id, 'd');

    // El derecho tampoco la elige: abre el menú.
    await pulsar('c', kSecondaryMouseButton);
    expect(c.notaSeleccionada!.id, 'd');
    expect(entrada('Cerrar').onPressed, isNotNull);
    expect(entrada('Cerrar las demás').onPressed, isNotNull);
    await p.tap(find.text('Cerrar las de la derecha'));
    await p.pumpAndSettle();
    expect(orden(c), ['a', 'c']);
    expect(c.notaSeleccionada!.id, 'c');
    expect(find.text('Cerrar las demás'), findsNothing);

    // A la derecha de la última no queda nada que cerrar.
    await pulsar('c', kSecondaryMouseButton);
    expect(entrada('Cerrar las de la derecha').onPressed, isNull);
    await p.tap(find.text('Cerrar las demás'));
    await p.pumpAndSettle();
    expect(orden(c), ['c']);
    expect(pintadas(p), ['c']);

    await pulsar('c', kSecondaryMouseButton);
    expect(entrada('Cerrar las demás').onPressed, isNull);
    expect(entrada('Cerrar las de la derecha').onPressed, isNull);
    await p.tap(find.widgetWithText(MenuItemButton, 'Cerrar'));
    await p.pumpAndSettle();
    expect(orden(c), isEmpty);
    expect(p.takeException(), isNull);
  }, variant: TargetPlatformVariant.desktop());

  test('La última pestaña cerrada se puede reabrir', () async {
    final c = await abrir(cuantas: 4);
    addTearDown(c.dispose);
    expect(c.hayPestanaCerrada, isFalse);
    c.reabrirPestana();
    expect(orden(c), ['a', 'b', 'c', 'd']);

    c
      ..cerrarPestana('b')
      ..cerrarPestana('d');
    expect(orden(c), ['a', 'c']);
    expect(c.hayPestanaCerrada, isTrue);
    // Vuelven de la última a la primera, y la reabierta queda a la vista.
    c.reabrirPestana();
    expect(orden(c), ['a', 'c', 'd']);
    expect(c.notaSeleccionada!.id, 'd');
    c.reabrirPestana();
    expect(orden(c), ['a', 'c', 'd', 'b']);
    expect(c.notaSeleccionada!.id, 'b');
    expect(c.hayPestanaCerrada, isFalse);

    // Las cerradas de golpe también, y la que se abre a mano ya no cuenta.
    c.cerrarOtrasPestanas('a');
    expect(orden(c), ['a']);
    c.seleccionarNota('b');
    c.reabrirPestana();
    expect(orden(c), ['a', 'b', 'd']);
    c.reabrirPestana();
    expect(orden(c), ['a', 'b', 'd', 'c']);
    expect(c.hayPestanaCerrada, isFalse);

    // Una nota en la papelera no se reabre.
    c.cerrarPestanasALaDerecha('a');
    c.enviarPapelera('c');
    c.reabrirPestana();
    expect(orden(c), ['a', 'd']);
    c.reabrirPestana();
    expect(orden(c), ['a', 'd', 'b']);
    expect(c.hayPestanaCerrada, isFalse);

    // Cada espacio reabre las suyas.
    final principal = c.espacioActivo;
    c.cerrarPestana('d');
    expect(c.crearEspacio('Trabajo'), isNull);
    expect(c.hayPestanaCerrada, isFalse);
    c.reabrirPestana();
    expect(c.espacioActivo, isNot(principal));
    c.cambiarEspacio(principal);
    expect(c.hayPestanaCerrada, isTrue);
    c.reabrirPestana();
    expect(orden(c), ['a', 'b', 'd']);
  });

  testWidgets('Ctrl+W cierra la pestaña y Ctrl+Mayús+T la reabre', (p) async {
    final c = await preparar(p);
    expect(orden(c), ['a', 'b', 'c']);
    expect(c.notaSeleccionada!.id, 'c');

    Future<void> pulsar(LogicalKeyboardKey tecla, {bool mayus = false}) async {
      await p.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      if (mayus) await p.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await p.sendKeyEvent(tecla);
      if (mayus) await p.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await p.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await p.pumpAndSettle();
    }

    await pulsar(LogicalKeyboardKey.keyW);
    expect(orden(c), ['a', 'b']);
    expect(pintadas(p), ['a', 'b']);
    expect(c.notaSeleccionada!.id, 'b');
    await pulsar(LogicalKeyboardKey.keyT, mayus: true);
    expect(orden(c), ['a', 'b', 'c']);
    expect(c.notaSeleccionada!.id, 'c');
    // Sin nada que reabrir, el atajo no hace nada.
    await pulsar(LogicalKeyboardKey.keyT, mayus: true);
    expect(orden(c), ['a', 'b', 'c']);

    // Los dos están en la paleta de comandos.
    await pulsar(LogicalKeyboardKey.keyP, mayus: true);
    await p.enterText(
      find.byKey(const Key('apertura-rapida')),
      '>cerrar pestaña',
    );
    await p.pumpAndSettle();
    expect(find.text('Reabrir pestaña cerrada'), findsNothing);
    await p.tap(find.text('Cerrar pestaña'));
    await p.pumpAndSettle();
    expect(orden(c), ['a', 'b']);
    await pulsar(LogicalKeyboardKey.keyP, mayus: true);
    await p.enterText(find.byKey(const Key('apertura-rapida')), '>reabrir');
    await p.pumpAndSettle();
    await p.tap(find.text('Reabrir pestaña cerrada'));
    await p.pumpAndSettle();
    expect(orden(c), ['a', 'b', 'c']);
    expect(p.takeException(), isNull);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));
}
