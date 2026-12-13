// Búsquedas guardadas en la interfaz (EVO-05): guardar desde la columna,
// abrir desde el panel lateral y desde la paleta, renombrar y eliminar, con
// ratón, con teclado y en un teléfono con el texto ampliado.
// ignore_for_file: deprecated_member_use
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/gestures.dart' show kSecondaryMouseButton;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/aplicacion_notekat.dart';
import 'package:notekat/dominio/boveda.dart';
import 'package:notekat/dominio/nota.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';
import 'package:notekat/interfaz/componentes/apertura_rapida.dart';
import 'package:notekat/interfaz/componentes/panel_boveda.dart';

import 'soporte/repositorio_memoria.dart';

const _movil = Size(360, 640);
const _ancha = Size(1400, 900);

Nota _nota(
  String id,
  String titulo,
  String contenido, {
  String carpeta = '',
  required int dia,
}) => Nota(
  id: id,
  titulo: titulo,
  contenido: contenido,
  carpeta: carpeta,
  creadaEl: DateTime(2026, 4, dia),
  modificadaEl: DateTime(2026, 5, dia),
);

Boveda _boveda() => Boveda(
  carpetas: const ['Trabajo', 'Casa'],
  notas: [
    _nota(
      'ana',
      'Reunión con Ana',
      '#pendiente Orden del día.',
      carpeta: 'Trabajo',
      dia: 6,
    ),
    _nota(
      'equipo',
      'Reunión de equipo',
      'Acta.\n\n#pendiente',
      carpeta: 'Trabajo',
      dia: 5,
    ),
    _nota(
      'cerrada',
      'Reunión cerrada',
      'Ya se celebró. #hecha',
      carpeta: 'Trabajo',
      dia: 4,
    ),
    _nota('compra', 'Compra', '#pendiente Folios y tinta.', dia: 3),
    _nota('borrador', 'Borrador', 'Sin nada todavía.', dia: 2),
  ],
  idSeleccionada: 'borrador',
);

String _fotografia(ControladorBoveda c) =>
    jsonEncode([for (final nota in c.todasLasNotas) nota.aJson()]);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await GestorIdiomas.instancia.cargar();
    // Con la letra de verdad: lo que cabe o no cabe es lo que verá quien la
    // use.
    for (final (nombre, ruta) in [
      ('Inter', 'recursos/fuentes/Inter.ttf'),
      ('JetBrainsMono', 'recursos/fuentes/JetBrainsMono.ttf'),
    ]) {
      final bytes = File(ruta).readAsBytesSync();
      await (FontLoader(
        nombre,
      )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
    }
  });
  tearDown(() => GestorIdiomas.instancia.actual = 'es');

  Future<ControladorBoveda> preparar(
    WidgetTester p,
    Size tamano, {
    String idioma = 'es',
    Boveda? boveda,
  }) async {
    p.view.devicePixelRatio = 1;
    p.view.physicalSize = tamano;
    addTearDown(p.view.reset);
    addTearDown(p.platformDispatcher.clearAllTestValues);
    GestorIdiomas.instancia.actual = idioma;
    final c = ControladorBoveda(
      RepositorioMemoria()..guardada = boveda ?? _boveda(),
      reloj: () => DateTime(2026, 6, 1, 9),
    );
    await c.inicializar();
    addTearDown(c.dispose);
    c.configurar('idioma', idioma);
    c.cambiarModoEditor(ModoEditor.leer);
    await p.pumpWidget(AplicacionNotekat(controller: c));
    await p.pumpAndSettle();
    return c;
  }

  final panel = find.byType(PanelBoveda);
  final campoBoveda = find.byKey(const Key('sidebar-search'));
  final guardar = find.byKey(const Key('guardar-busqueda'));
  final dialogo = find.byType(AlertDialog);
  final campoNombre = find.descendant(
    of: dialogo,
    matching: find.byType(TextField),
  );
  // La superficie del diálogo, no la capa que ocupa toda la pantalla.
  final cajaDialogo = find
      .descendant(of: dialogo, matching: find.byType(Material))
      .first;
  final paleta = find.byType(AperturaRapida);
  final campoPaleta = find.byKey(const Key('apertura-rapida'));

  Finder fila(String id) =>
      find.descendant(of: panel, matching: find.byKey(ValueKey('nota-$id')));
  Finder guardada(String id) => find.descendant(
    of: panel,
    matching: find.byKey(ValueKey('busqueda-$id')),
  );
  Finder enPanel(String texto) =>
      find.descendant(of: panel, matching: find.text(texto));

  /// Las notas de la lista, en el orden en que se ven.
  List<String> listadas(WidgetTester p, ControladorBoveda c) {
    final visibles = [
      for (final nota in c.notasVisibles)
        if (fila(nota.id).evaluate().isNotEmpty) nota.id,
    ];
    visibles.sort(
      (a, b) => p.getTopLeft(fila(a)).dy.compareTo(p.getTopLeft(fila(b)).dy),
    );
    return visibles;
  }

  bool focoDentroDe(Finder zona) {
    final foco = FocusManager.instance.primaryFocus?.context;
    if (foco == null) return false;
    final raiz = zona.evaluate().single;
    var dentro = false;
    foco.visitAncestorElements((elemento) {
      dentro = elemento == raiz;
      return !dentro;
    });
    return dentro;
  }

  Future<void> pulsar(
    WidgetTester p,
    LogicalKeyboardKey tecla, {
    bool mayus = false,
    bool control = false,
  }) async {
    if (control) await p.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    if (mayus) await p.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await p.sendKeyEvent(tecla);
    if (mayus) await p.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    if (control) await p.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await p.pumpAndSettle();
  }

  /// El foco del teclado, en el control que lleva ese icono.
  Future<void> enfocar(WidgetTester p, Finder control) async {
    Focus.of(
      p.element(find.descendant(of: control, matching: find.byType(Icon))),
    ).requestFocus();
    await p.pump();
  }

  /// Con el tabulador, hasta que el foco quede dentro de [zona] y fuera de
  /// [salvo]: una fila lleva dentro su botón de opciones, que es otra parada.
  /// [atras] lo recorre con Mayús+Tab: hacia delante, el editor se queda con
  /// el tabulador y no se da la vuelta.
  Future<void> tabularHasta(
    WidgetTester p,
    Finder zona, {
    Finder? salvo,
    bool atras = false,
  }) async {
    bool llegado() =>
        focoDentroDe(zona) && (salvo == null || !focoDentroDe(salvo));
    for (var i = 0; i < 80 && !llegado(); i++) {
      await pulsar(p, LogicalKeyboardKey.tab, mayus: atras);
    }
    expect(llegado(), isTrue, reason: 'no se llega con el tabulador');
  }

  Future<void> derecho(WidgetTester p, Offset punto) async {
    final gesto = await p.startGesture(
      punto,
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryMouseButton,
    );
    await gesto.up();
    await p.pumpAndSettle();
  }

  /// Lo que la columna tiene puesto se filtra a mano: la etiqueta, desde su
  /// sección; el texto, en el buscador.
  Future<void> filtrar(
    WidgetTester p, {
    String? etiqueta,
    String? texto,
  }) async {
    if (etiqueta != null) {
      if (enPanel('#$etiqueta').evaluate().isEmpty) {
        await p.tap(enPanel(t('ETIQUETAS')));
        await p.pumpAndSettle();
      }
      await p.tap(enPanel('#$etiqueta').last);
      await p.pumpAndSettle();
    }
    if (texto != null) {
      if (campoBoveda.evaluate().isEmpty) {
        await p.tap(find.byKey(const Key('alternar-buscador')));
        await p.pumpAndSettle();
      }
      await p.enterText(campoBoveda, texto);
      await p.pumpAndSettle();
    }
  }

  /// Vuelve a todas las notas, sin texto en el buscador.
  Future<void> salir(WidgetTester p, ControladorBoveda c) async {
    await p.tap(find.byKey(const Key('filtro-todas')));
    await p.pumpAndSettle();
    if (c.busqueda.isNotEmpty) {
      await p.tap(find.byTooltip(t('Limpiar búsqueda')));
      await p.pumpAndSettle();
    }
    expect(c.busquedaAbierta, isNull);
  }

  testWidgets(
    'Se guarda desde la columna, se abre desde el panel lateral, sigue a '
    'las notas, se renombra y se elimina sin tocar ninguna',
    (p) async {
      final semantica = p.ensureSemantics();
      final c = await preparar(p, _ancha);
      final seccion = enPanel('BÚSQUEDAS GUARDADAS');
      // Sin nada que guardar ni nada guardado, la sección no ocupa sitio.
      expect(seccion, findsNothing);
      expect(guardar, findsNothing);

      await filtrar(p, etiqueta: 'pendiente', texto: 'reunión');
      expect(listadas(p, c), ['ana', 'equipo']);
      expect(seccion, findsOneWidget);
      expect(guardar, findsOneWidget);
      expect(find.byTooltip('Guardar búsqueda'), findsOneWidget);
      final boton = p.getSemantics(guardar);
      expect(boton.tooltip, 'Guardar búsqueda');
      expect(boton.flagsCollection.isButton, isTrue);

      // Sin nombre no se guarda, y se dice por qué.
      await p.tap(guardar);
      await p.pumpAndSettle();
      expect(dialogo, findsOneWidget);
      expect(find.text('Nombre de la búsqueda'), findsOneWidget);
      await p.tap(find.text('Guardar'));
      await p.pumpAndSettle();
      expect(find.text('Escribe un nombre para la búsqueda.'), findsOneWidget);
      expect(c.busquedasGuardadas, isEmpty);
      await p.enterText(campoNombre, 'Reuniones pendientes');
      await p.testTextInput.receiveAction(TextInputAction.done);
      await p.pumpAndSettle();
      expect(dialogo, findsNothing);

      // Queda en el panel lateral, señalada como la que se está viendo, y
      // la lista lleva su nombre. Ya no se ofrece guardarla.
      final id = c.busquedasGuardadas.single.id;
      expect(guardada(id), findsOneWidget);
      expect(enPanel('Reuniones pendientes'), findsNWidgets(2));
      expect(enPanel('RESULTADOS'), findsNothing);
      expect(guardar, findsNothing);
      final rotulo = find.descendant(
        of: guardada(id),
        matching: find.text('Reuniones pendientes'),
      );
      expect(p.widget<Text>(rotulo).style!.fontWeight, FontWeight.w600);
      final pulsable = find
          .descendant(of: guardada(id), matching: find.byType(InkWell))
          .first;
      expect(
        p.getSemantics(pulsable),
        containsSemantics(
          label: 'Reuniones pendientes',
          isButton: true,
          hasSelectedState: true,
          isSelected: true,
          hasTapAction: true,
        ),
      );
      expect(listadas(p, c), ['ana', 'equipo']);

      // Fuera de ella deja de estar señalada y la lista vuelve a ser la de
      // siempre.
      await salir(p, c);
      expect(p.widget<Text>(rotulo).style!.fontWeight, FontWeight.w400);
      expect(
        p.getSemantics(pulsable),
        containsSemantics(hasSelectedState: true, isSelected: false),
      );
      expect(enPanel('Reuniones pendientes'), findsOneWidget);
      expect(campoBoveda, findsOneWidget);
      expect(p.widget<TextField>(campoBoveda).controller!.text, isEmpty);

      // Al pulsarla en el panel lateral vuelven el texto, la etiqueta y las
      // notas que tocan.
      await p.tap(guardada(id));
      await p.pumpAndSettle();
      expect(c.busquedaAbierta!.id, id);
      expect(p.widget<TextField>(campoBoveda).controller!.text, 'reunión');
      expect(c.tag, 'pendiente');
      expect(listadas(p, c), ['ana', 'equipo']);
      expect(fila('cerrada'), findsNothing);
      expect(fila('borrador'), findsNothing);

      // No es una lista congelada: la nota que pasa a cumplir los criterios
      // aparece al dejar de escribir, y la que deja de cumplirlos se va.
      c.actualizarContenido('borrador', 'Otra reunión. #pendiente');
      await p.pump(const Duration(milliseconds: 400));
      await p.pumpAndSettle();
      expect(listadas(p, c), ['borrador', 'ana', 'equipo']);
      c.actualizarContenido('ana', 'Hecho.');
      await p.pump(const Duration(milliseconds: 400));
      await p.pumpAndSettle();
      expect(listadas(p, c), ['borrador', 'equipo']);
      c.actualizarContenido('borrador', 'Sin nada todavía.');
      c.actualizarContenido('ana', '#pendiente Orden del día.');
      await p.pump(const Duration(milliseconds: 400));
      await p.pumpAndSettle();

      // Renombrar, desde el botón de opciones de su fila.
      await p.tap(find.byTooltip('Acciones de Reuniones pendientes'));
      await p.pumpAndSettle();
      await p.tap(find.text('Renombrar búsqueda').last);
      await p.pumpAndSettle();
      expect(
        p.widget<TextField>(campoNombre).controller!.text,
        'Reuniones pendientes',
      );
      await p.enterText(campoNombre, 'Reuniones por preparar');
      await p.tap(find.text('Guardar'));
      await p.pumpAndSettle();
      expect(dialogo, findsNothing);
      expect(c.busquedasGuardadas.single.nombre, 'Reuniones por preparar');
      expect(c.busquedasGuardadas.single.id, id);
      expect(enPanel('Reuniones por preparar'), findsNWidgets(2));
      expect(enPanel('Reuniones pendientes'), findsNothing);

      // Eliminar pide confirmación y dice que las notas no cambian.
      final antes = _fotografia(c);
      await derecho(p, p.getCenter(guardada(id)));
      await p.tap(find.text('Eliminar búsqueda'));
      await p.pumpAndSettle();
      expect(
        find.text(
          'Se eliminará la búsqueda guardada «Reuniones por preparar». '
          'Las notas no cambian.',
        ),
        findsOneWidget,
      );
      await p.tap(find.text('Cancelar'));
      await p.pumpAndSettle();
      expect(c.busquedasGuardadas, hasLength(1));
      await derecho(p, p.getCenter(guardada(id)));
      await p.tap(find.text('Eliminar búsqueda'));
      await p.pumpAndSettle();
      await p.tap(find.text('Eliminar'));
      await p.pumpAndSettle();

      // Se va la fila; la columna vuelve a todas las notas, sin texto, y las
      // notas son las mismas.
      expect(c.busquedasGuardadas, isEmpty);
      expect(guardada(id), findsNothing);
      expect(seccion, findsNothing);
      expect(c.busqueda, isEmpty);
      expect(c.tag, isNull);
      expect(c.notasVisibles, hasLength(5));
      expect(_fotografia(c), antes);
      expect(p.takeException(), isNull);
      semantica.dispose();
    },
    variant: TargetPlatformVariant.only(TargetPlatform.linux),
  );

  testWidgets(
    'Con el teclado: se guarda y se abre desde la paleta de comandos y la '
    'apertura rápida, la fila se abre con Intro, y se renombra y se elimina '
    'desde la paleta',
    (p) async {
      final c = await preparar(p, _ancha);
      c.cambiarFiltro(FiltroNotas.todas, conEtiqueta: 'pendiente');
      await p.pumpAndSettle();

      // Guardar: Ctrl+Mayús+P, el comando, el nombre e Intro.
      await pulsar(p, LogicalKeyboardKey.keyP, control: true, mayus: true);
      expect(paleta, findsOneWidget);
      await p.enterText(campoPaleta, '>guardar busq');
      await p.pumpAndSettle();
      expect(
        find.descendant(of: paleta, matching: find.text('Guardar búsqueda')),
        findsOneWidget,
      );
      await p.testTextInput.receiveAction(TextInputAction.done);
      await p.pumpAndSettle();
      expect(paleta, findsNothing);
      expect(dialogo, findsOneWidget);
      await p.enterText(campoNombre, 'Pendientes');
      await p.testTextInput.receiveAction(TextInputAction.done);
      await p.pumpAndSettle();
      final id = c.busquedasGuardadas.single.id;
      expect(c.busquedaAbierta!.id, id);
      expect(guardada(id), findsOneWidget);

      // Ya guardada, la paleta no ofrece guardarla y sí abrirla.
      c.cambiarFiltro(FiltroNotas.todas);
      await p.pumpAndSettle();
      expect(c.busquedaAbierta, isNull);
      await pulsar(p, LogicalKeyboardKey.keyP, control: true, mayus: true);
      await p.enterText(campoPaleta, '>guardar busq');
      await p.pumpAndSettle();
      expect(
        find.text('No hay ningún comando con ese nombre.'),
        findsOneWidget,
      );
      await p.enterText(campoPaleta, '>busqueda pendientes');
      await p.pumpAndSettle();
      expect(
        find.descendant(
          of: paleta,
          matching: find.text('Abrir la búsqueda «Pendientes»'),
        ),
        findsOneWidget,
      );
      await p.testTextInput.receiveAction(TextInputAction.done);
      await p.pumpAndSettle();
      expect(paleta, findsNothing);
      expect(c.busquedaAbierta!.id, id);
      expect(c.tag, 'pendiente');

      // En la apertura rápida aparece por su nombre, delante de las notas,
      // con lo que busca debajo.
      c.cambiarFiltro(FiltroNotas.todas);
      c.crearNota(titulo: 'Pendientes de la semana');
      await p.pumpAndSettle();
      await pulsar(p, LogicalKeyboardKey.keyP, control: true);
      expect(paleta, findsOneWidget);
      // Sin nada escrito, solo notas.
      expect(
        find.descendant(of: paleta, matching: find.text('Pendientes')),
        findsNothing,
      );
      await p.enterText(campoPaleta, 'pendien');
      await p.pumpAndSettle();
      final ofrecida = find.descendant(
        of: paleta,
        matching: find.text('Pendientes'),
      );
      final nota = find.descendant(
        of: paleta,
        matching: find.text('Pendientes de la semana'),
      );
      expect(ofrecida, findsOneWidget);
      expect(nota, findsOneWidget);
      expect(p.getTopLeft(ofrecida).dy, lessThan(p.getTopLeft(nota).dy));
      expect(
        find.descendant(
          of: paleta,
          matching: find.text('Búsqueda guardada · #pendiente'),
        ),
        findsOneWidget,
      );
      // La segunda fila sigue siendo la nota: Intro en ella la abre.
      await pulsar(p, LogicalKeyboardKey.arrowDown);
      await p.testTextInput.receiveAction(TextInputAction.done);
      await p.pumpAndSettle();
      expect(c.notaSeleccionada!.titulo, 'Pendientes de la semana');
      expect(c.busquedaAbierta, isNull);
      // Y la primera, la búsqueda guardada.
      await pulsar(p, LogicalKeyboardKey.keyP, control: true);
      await p.enterText(campoPaleta, 'pendien');
      await p.pumpAndSettle();
      await p.testTextInput.receiveAction(TextInputAction.done);
      await p.pumpAndSettle();
      expect(paleta, findsNothing);
      expect(c.busquedaAbierta!.id, id);

      // En el panel lateral se llega a su fila con el tabulador e Intro la
      // abre.
      c.cambiarFiltro(FiltroNotas.todas);
      await p.pumpAndSettle();
      final opciones = find.byTooltip('Acciones de Pendientes');
      await enfocar(p, find.byKey(const Key('filtro-todas')));
      await tabularHasta(p, guardada(id), salvo: opciones, atras: true);
      await pulsar(p, LogicalKeyboardKey.enter);
      expect(c.busquedaAbierta!.id, id);
      expect(listadas(p, c), ['ana', 'equipo', 'compra']);

      // Desde la fila, Mayús+F10 abre su menú, y también Intro en su botón
      // de opciones, que es otra parada del tabulador.
      await pulsar(p, LogicalKeyboardKey.f10, mayus: true);
      expect(find.text('Renombrar búsqueda'), findsOneWidget);
      expect(find.text('Eliminar búsqueda'), findsOneWidget);
      await p.tapAt(const Offset(900, 600));
      await p.pumpAndSettle();
      expect(find.text('Eliminar búsqueda'), findsNothing);
      await tabularHasta(p, opciones);
      await pulsar(p, LogicalKeyboardKey.enter);
      expect(find.text('Eliminar búsqueda'), findsOneWidget);
      await pulsar(p, LogicalKeyboardKey.escape);
      expect(find.text('Eliminar búsqueda'), findsNothing);

      // Sin ratón, renombrar y eliminar la que se está viendo son comandos
      // de la paleta.
      await pulsar(p, LogicalKeyboardKey.keyP, control: true, mayus: true);
      await p.enterText(campoPaleta, '>renombrar busq');
      await p.pumpAndSettle();
      await p.testTextInput.receiveAction(TextInputAction.done);
      await p.pumpAndSettle();
      expect(dialogo, findsOneWidget);
      await p.enterText(campoNombre, 'Por hacer');
      await p.testTextInput.receiveAction(TextInputAction.done);
      await p.pumpAndSettle();
      expect(dialogo, findsNothing);
      expect(c.busquedaAbierta!.nombre, 'Por hacer');
      await pulsar(p, LogicalKeyboardKey.keyP, control: true, mayus: true);
      await p.enterText(campoPaleta, '>eliminar busq');
      await p.pumpAndSettle();
      await p.testTextInput.receiveAction(TextInputAction.done);
      await p.pumpAndSettle();
      expect(dialogo, findsOneWidget);
      await tabularHasta(p, find.widgetWithText(FilledButton, 'Eliminar'));
      await pulsar(p, LogicalKeyboardKey.enter);
      expect(dialogo, findsNothing);
      expect(c.busquedasGuardadas, isEmpty);
      expect(c.tag, isNull);
      expect(p.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.linux),
  );

  testWidgets(
    'El menú de la columna también ofrece guardar, cada espacio enseña solo '
    'las suyas y la que ha perdido su carpeta lo avisa',
    (p) async {
      final semantica = p.ensureSemantics();
      final c = await preparar(p, _ancha);
      c.cambiarListado(enArbol: false);
      await p.pumpAndSettle();
      // Con la carpeta como filtro: botón derecho en el hueco de la lista.
      await p.tap(enPanel('Trabajo'));
      await p.pumpAndSettle();
      expect(c.carpeta, 'Trabajo');
      final lista = p.getRect(
        find.descendant(of: panel, matching: find.byType(ListView)).last,
      );
      await derecho(p, lista.bottomCenter - const Offset(0, 20));
      await p.tap(find.text('Guardar búsqueda'));
      await p.pumpAndSettle();
      await p.enterText(campoNombre, 'Cosas del trabajo');
      await p.tap(find.text('Guardar'));
      await p.pumpAndSettle();
      final id = c.busquedasGuardadas.single.id;
      expect(guardada(id), findsOneWidget);
      // Sin filtro no hay nada que guardar: el menú no lo ofrece.
      await p.tap(find.byKey(const Key('filtro-todas')));
      await p.pumpAndSettle();
      await derecho(p, lista.bottomCenter - const Offset(0, 20));
      expect(find.widgetWithText(MenuItemButton, 'Nueva nota'), findsOneWidget);
      expect(find.text('Guardar búsqueda'), findsNothing);
      // Fuera del menú, el primer toque solo lo cierra.
      await p.tapAt(const Offset(900, 600));
      await p.pumpAndSettle();
      expect(find.byType(MenuItemButton), findsNothing);

      // En otro espacio no se ve ni queda nada puesto.
      await p.tap(guardada(id));
      await p.pumpAndSettle();
      expect(c.busquedaAbierta!.id, id);
      expect(c.crearEspacio('Personal'), isNull);
      await p.pumpAndSettle();
      expect(guardada(id), findsNothing);
      expect(enPanel('BÚSQUEDAS GUARDADAS'), findsNothing);
      expect(enPanel('Cosas del trabajo'), findsNothing);
      expect(c.carpeta, isNull);
      expect(c.notasVisibles, isEmpty);
      c.cambiarEspacio('');
      await p.pumpAndSettle();
      expect(guardada(id), findsOneWidget);
      expect(c.busquedaAbierta, isNull);
      expect(c.notasVisibles, hasLength(5));

      // Eliminada la carpeta, la fila lo avisa y, abierta, lo explica en
      // lugar de la lista.
      const aviso = 'La carpeta «Trabajo» ya no existe.';
      expect(find.byTooltip(aviso), findsNothing);
      c.eliminarCarpeta('Trabajo');
      await p.pumpAndSettle();
      expect(
        find.descendant(of: guardada(id), matching: find.byTooltip(aviso)),
        findsOneWidget,
      );
      // El lector de pantalla lo oye con el nombre de la fila.
      expect(
        p
            .getSemantics(
              find
                  .descendant(of: guardada(id), matching: find.byType(InkWell))
                  .first,
            )
            .label,
        allOf(contains('Cosas del trabajo'), contains(aviso)),
      );
      await p.tap(guardada(id));
      await p.pumpAndSettle();
      expect(c.busquedaAbierta!.id, id);
      expect(c.notasVisibles, isEmpty);
      expect(enPanel(aviso), findsOneWidget);
      expect(p.takeException(), isNull);
      semantica.dispose();
    },
    variant: TargetPlatformVariant.only(TargetPlatform.linux),
  );

  for (final idioma in ['es', 'de']) {
    testWidgets(
      'En el teléfono, a 360 × 640 y con el texto hasta el 200 %, guardar, '
      'abrir desde el cajón y desde la paleta, renombrar y eliminar caben '
      'sin desbordes: $idioma',
      (p) async {
        final c = await preparar(p, _movil, idioma: idioma);
        final antes = _fotografia(c);
        const pantalla = Rect.fromLTWH(0, 0, 360, 640);
        // Con el nombre más largo que se admite.
        final nombre = 'Reuniones pendientes de preparar con todo el equipo'
            .padRight(BusquedaGuardada.maximoNombre, '.');
        expect(nombre.length, BusquedaGuardada.maximoNombre);
        final errores = <String>[];
        Future<void> asentar(String donde) async {
          final anterior = FlutterError.onError;
          FlutterError.onError = (detalle) => errores.add(
            '$donde: ${detalle.exceptionAsString().split('\n').first}',
          );
          await p.pumpAndSettle();
          FlutterError.onError = anterior;
        }

        void dentro(Finder que, String donde) {
          final caja = p.getRect(que);
          if (pantalla.expandToInclude(caja) != pantalla) {
            errores.add('$donde: $caja se sale de la pantalla');
          }
        }

        // Con la letra grande no todas las filas están construidas a la vez:
        // la lista se comprueba en el controlador y por su primera fila.
        void comprobarLista(String donde) {
          expect(c.notasVisibles.map((nota) => nota.id), [
            'ana',
            'equipo',
            'cerrada',
          ], reason: donde);
          expect(fila('ana'), findsOneWidget, reason: donde);
        }

        for (final escala in [1.0, 1.5, 2.0]) {
          final donde = '${(escala * 100).toInt()} %';
          p.platformDispatcher.textScaleFactorTestValue = escala;
          await asentar('$donde, inicio');

          // En el cajón: se filtra por la etiqueta y se escribe.
          await p.tap(find.byTooltip(t('Abrir bóveda')));
          await asentar('$donde, cajón');
          expect(panel, findsOneWidget, reason: donde);
          await p.tap(find.byKey(const Key('alternar-buscador')));
          await asentar('$donde, buscador');
          await p.enterText(campoBoveda, 'reunión');
          await asentar('$donde, consulta');
          expect(guardar, findsOneWidget, reason: donde);
          dentro(guardar, '$donde, botón de guardar');
          expect(
            p.getSize(guardar).shortestSide,
            greaterThanOrEqualTo(40),
            reason: donde,
          );
          await p.ensureVisible(guardar);
          await p.tap(guardar);
          await asentar('$donde, diálogo de guardar');
          expect(dialogo, findsOneWidget, reason: donde);
          dentro(cajaDialogo, '$donde, diálogo de guardar');
          await p.enterText(campoNombre, nombre);
          await asentar('$donde, nombre');
          await p.ensureVisible(find.text(t('Guardar')));
          await p.tap(find.text(t('Guardar')));
          await asentar('$donde, guardada');
          expect(dialogo, findsNothing, reason: donde);
          final id = c.busquedasGuardadas.single.id;
          expect(c.busquedaAbierta!.id, id, reason: donde);
          expect(guardada(id), findsOneWidget, reason: donde);
          dentro(guardada(id), '$donde, fila');
          expect(
            p.getSize(guardada(id)).height,
            greaterThanOrEqualTo(40),
            reason: donde,
          );
          comprobarLista(donde);

          // Se sale y se vuelve a abrir desde el cajón: sigue abierto, con
          // los resultados a la vista.
          await p.ensureVisible(find.byKey(const Key('filtro-todas')));
          await p.tap(find.byKey(const Key('filtro-todas')));
          await asentar('$donde, todas');
          await p.tap(find.byTooltip(t('Limpiar búsqueda')));
          await asentar('$donde, limpia');
          expect(c.busquedaAbierta, isNull, reason: donde);
          await p.ensureVisible(guardada(id));
          await p.tap(guardada(id));
          await asentar('$donde, abierta en el cajón');
          expect(c.busquedaAbierta!.id, id, reason: donde);
          expect(panel, findsOneWidget, reason: donde);
          comprobarLista(donde);

          // Desde «Buscar notas», con el cajón cerrado: lo vuelve a abrir.
          await p.ensureVisible(find.byKey(const Key('filtro-todas')));
          await p.tap(find.byKey(const Key('filtro-todas')));
          await asentar('$donde, todas otra vez');
          await p.tap(find.byTooltip(t('Limpiar búsqueda')));
          await asentar('$donde, limpia otra vez');
          await p.tapAt(const Offset(340, 320));
          await asentar('$donde, cajón cerrado');
          expect(panel, findsNothing, reason: donde);
          await p.tap(find.byKey(const Key('movil-buscar')));
          await asentar('$donde, buscar notas');
          await p.enterText(campoPaleta, 'pendientes de preparar');
          await asentar('$donde, nombre en la paleta');
          final ofrecida = find.descendant(
            of: paleta,
            matching: find.text(nombre),
          );
          expect(ofrecida, findsOneWidget, reason: donde);
          final filaPaleta = find.ancestor(
            of: ofrecida,
            matching: find.byType(InkWell),
          );
          final hueco = p.getRect(filaPaleta);
          for (final texto
              in find
                  .descendant(of: filaPaleta, matching: find.byType(Text))
                  .evaluate()) {
            final caja = p.getRect(find.byWidget(texto.widget));
            if (caja.top < hueco.top || caja.bottom > hueco.bottom) {
              errores.add('$donde: el texto $caja se sale de su fila $hueco');
            }
          }
          await p.tap(ofrecida);
          await asentar('$donde, abierta desde la paleta');
          expect(paleta, findsNothing, reason: donde);
          expect(c.busquedaAbierta!.id, id, reason: donde);
          expect(panel, findsOneWidget, reason: donde);
          comprobarLista(donde);

          // Renombrar y eliminar, desde el botón de opciones de la fila.
          final opciones = find.descendant(
            of: guardada(id),
            matching: find.byIcon(Icons.more_horiz),
          );
          await p.ensureVisible(opciones);
          dentro(opciones, '$donde, botón de opciones');
          expect(
            p
                .getSize(
                  find.ancestor(
                    of: opciones,
                    matching: find.byType(IconButton),
                  ),
                )
                .shortestSide,
            greaterThanOrEqualTo(40),
            reason: donde,
          );
          await p.tap(opciones);
          await asentar('$donde, menú');
          for (final entrada in ['Renombrar búsqueda', 'Eliminar búsqueda']) {
            expect(find.text(t(entrada)), findsOneWidget, reason: donde);
            dentro(
              find.widgetWithText(MenuItemButton, t(entrada)),
              '$donde, $entrada',
            );
          }
          await p.tap(find.text(t('Renombrar búsqueda')));
          await asentar('$donde, diálogo de renombrar');
          dentro(cajaDialogo, '$donde, diálogo de renombrar');
          await p.enterText(campoNombre, 'Breve');
          await p.ensureVisible(find.text(t('Guardar')));
          await p.tap(find.text(t('Guardar')));
          await asentar('$donde, renombrada');
          expect(c.busquedasGuardadas.single.nombre, 'Breve', reason: donde);

          await p.ensureVisible(opciones);
          await p.tap(opciones);
          await asentar('$donde, menú otra vez');
          await p.tap(find.text(t('Eliminar búsqueda')));
          await asentar('$donde, confirmar');
          dentro(cajaDialogo, '$donde, confirmar');
          final eliminar = find.widgetWithText(FilledButton, t('Eliminar'));
          await p.ensureVisible(eliminar);
          await p.tap(eliminar);
          await asentar('$donde, eliminada');
          expect(c.busquedasGuardadas, isEmpty, reason: donde);
          expect(c.busqueda, isEmpty, reason: donde);
          expect(_fotografia(c), antes, reason: donde);

          // El cajón se cierra para la vuelta siguiente.
          await p.tapAt(const Offset(340, 320));
          await asentar('$donde, fin');
          expect(panel, findsNothing, reason: donde);
        }
        expect(errores, isEmpty, reason: errores.join('\n'));
        expect(p.takeException(), isNull);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.android),
    );
  }
}
