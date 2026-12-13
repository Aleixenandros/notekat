// ignore_for_file: deprecated_member_use
import 'dart:ui' show PointerDeviceKind, SemanticsAction;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/aplicacion_notekat.dart';
import 'package:notekat/dominio/boveda.dart';
import 'package:notekat/dominio/nota.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';
import 'package:notekat/interfaz/componentes/apertura_rapida.dart';
import 'package:notekat/interfaz/componentes/lectura_markdown.dart';
import 'package:notekat/interfaz/componentes/panel_boveda.dart';

import 'soporte/repositorio_memoria.dart';

const _movil = Size(360, 640);
const _ancha = Size(1400, 900);

String _relleno(int desde, int cuantos) => List.generate(
  cuantos,
  (i) => 'Párrafo ${desde + i} de relleno.',
).join('\n\n');

/// Larga y sin encabezados: lo buscado queda muy abajo y se repite.
final _textoLargo = [
  _relleno(0, 60),
  'La canción del final.',
  _relleno(60, 25),
  'Otra CANCIÓN más.',
  _relleno(85, 25),
  'Y la última cancion.',
].join('\n\n');

Nota _nota(
  String id,
  String titulo,
  String contenido, {
  required DateTime fecha,
  bool favorita = true,
}) => Nota(
  id: id,
  titulo: titulo,
  contenido: contenido,
  creadaEl: fecha,
  modificadaEl: fecha,
  favorita: favorita,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GestorIdiomas.instancia.cargar());

  /// Treinta notas breves con «canción», la larga al final de la lista y
  /// una sin estrella, que el filtro de favoritas deja fuera.
  Future<ControladorBoveda> preparar(
    WidgetTester p,
    Size tamano, {
    ModoEditor modo = ModoEditor.leer,
    List<Nota> otras = const [],
  }) async {
    p.view.devicePixelRatio = 1;
    p.view.physicalSize = tamano;
    addTearDown(p.view.reset);
    GestorIdiomas.instancia.actual = 'es';
    final c = ControladorBoveda(
      RepositorioMemoria()
        ..guardada = Boveda(
          notas: [
            for (var i = 0; i < 30; i++)
              _nota(
                'n$i',
                'Nota ${'$i'.padLeft(2, '0')}',
                'Una canción breve, la número $i.',
                fecha: DateTime(2026, 3, 31 - i),
              ),
            _nota('larga', 'Larga', _textoLargo, fecha: DateTime(2026)),
            _nota(
              'ajena',
              'Ajena',
              'Otra canción, sin estrella.',
              fecha: DateTime(2026, 6),
              favorita: false,
            ),
            _nota('inicio', 'Inicio', 'Nada que ver.', fecha: DateTime(2025)),
            ...otras,
          ],
          idSeleccionada: 'inicio',
        ),
    );
    await c.inicializar();
    addTearDown(c.dispose);
    c.cambiarModoEditor(modo);
    await p.pumpWidget(AplicacionNotekat(controller: c));
    await p.pumpAndSettle();
    return c;
  }

  final panel = find.byType(PanelBoveda);
  final lista = find.descendant(of: panel, matching: find.byType(ListView));
  final campoBoveda = find.byKey(const Key('sidebar-search'));
  final barra = find.byKey(const Key('busqueda-lectura'));
  final resaltado = find.byKey(const Key('resaltado-lectura'));
  final editor = find.byKey(const Key('markdown-editor'));
  final paleta = find.byType(AperturaRapida);
  final campoPaleta = find.byKey(const Key('apertura-rapida'));
  final anterior = find.byKey(const Key('lectura-anterior'));
  final siguiente = find.byKey(const Key('lectura-siguiente'));
  final volver = find.byKey(const Key('lectura-volver'));
  final cerrar = find.byKey(const Key('lectura-cerrar'));

  Finder fila(String id) =>
      find.descendant(of: panel, matching: find.byKey(ValueKey('nota-$id')));

  Finder enBarra(String texto) =>
      find.descendant(of: barra, matching: find.textContaining(texto));

  Finder parrafo(String texto) => find.descendant(
    of: find.byType(CuerpoLectura),
    matching: find.text(texto, findRichText: true),
  );

  ScrollPosition posicionLista(WidgetTester p) => p
      .state<ScrollableState>(
        find.descendant(of: lista, matching: find.byType(Scrollable)),
      )
      .position;

  /// Abre la bóveda si hace falta, elige las favoritas y escribe la consulta.
  Future<void> buscarEnBoveda(WidgetTester p, String consulta) async {
    if (panel.evaluate().isEmpty) {
      await p.tap(find.byTooltip('Abrir bóveda'));
      await p.pumpAndSettle();
    }
    await p.tap(find.byKey(const Key('filtro-favoritas')));
    await p.pumpAndSettle();
    await p.tap(find.byKey(const Key('alternar-buscador')));
    await p.pumpAndSettle();
    await p.enterText(campoBoveda, consulta);
    await p.pumpAndSettle();
  }

  /// Desplaza la lista hasta la fila de la nota y la pulsa. Devuelve dónde
  /// estaba la lista en ese momento.
  Future<double> abrirDesdeLista(WidgetTester p, String id) async {
    final vista = find.descendant(of: lista, matching: find.byType(Scrollable));
    // Se busca hacia abajo: si la fila quedó arriba, se empieza otra vez.
    if (fila(id).evaluate().isEmpty) {
      posicionLista(p).jumpTo(0);
      await p.pump();
    }
    if (defaultTargetPlatform == TargetPlatform.android) {
      await p.scrollUntilVisible(fila(id), 120, scrollable: vista);
    } else {
      // Con ratón, arrastrar una fila la mueve de carpeta: se usa la rueda.
      final raton = TestPointer(1, PointerDeviceKind.mouse);
      await p.sendEventToBinding(raton.hover(p.getCenter(vista)));
      for (var i = 0; i < 50 && fila(id).evaluate().isEmpty; i++) {
        await p.sendEventToBinding(raton.scroll(const Offset(0, 120)));
        await p.pump();
      }
      await Scrollable.ensureVisible(p.element(fila(id)));
    }
    await p.pumpAndSettle();
    final desplazada = posicionLista(p).pixels;
    await p.tap(fila(id));
    await p.pumpAndSettle();
    return desplazada;
  }

  /// Cuántas coincidencias se pintan señaladas en la lectura y cuántas de
  /// ellas llevan además el contorno de la actual.
  ({int fondos, int contornos}) senaladas(WidgetTester p) {
    final primario = Theme.of(p.element(resaltado)).colorScheme.primary;
    var fondos = 0, contornos = 0;
    expect(
      resaltado,
      paints..everything((metodo, argumentos) {
        if (metodo != #drawRRect) return true;
        final pintura = argumentos[1] as Paint;
        // Del color principal y bien visible: otros recuadros no cuentan.
        // El pincel guarda el color con menos precisión: se compara en 8 bits.
        final opaco = pintura.color.withValues(alpha: 1).toARGB32();
        if (opaco != primario.toARGB32() || pintura.color.a < .2) return true;
        pintura.style == PaintingStyle.stroke ? contornos++ : fondos++;
        return true;
      }),
    );
    return (fondos: fondos, contornos: contornos);
  }

  /// El párrafo se ve entero dentro de la lectura de la nota.
  void esperarALaVista(WidgetTester p, String id, String texto) {
    final vista = p.getRect(find.byKey(PageStorageKey('preview-$id')));
    final caja = p.getRect(parrafo(texto));
    expect(caja.top, greaterThanOrEqualTo(vista.top), reason: texto);
    expect(caja.bottom, lessThanOrEqualTo(vista.bottom), reason: texto);
  }

  /// Ni el teclado en pantalla ni un campo de texto con el foco.
  void esperarTecladoCerrado(WidgetTester p) {
    expect(p.testTextInput.isVisible, isFalse, reason: 'teclado abierto');
    final foco = FocusManager.instance.primaryFocus?.context;
    expect(
      foco?.findAncestorWidgetOfExactType<EditableText>(),
      isNull,
      reason: 'un campo de texto tiene el foco',
    );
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

  /// El foco del teclado, en el control que lleva ese nombre.
  Future<void> enfocar(WidgetTester p, Finder control) async {
    Focus.of(
      p.element(find.descendant(of: control, matching: find.byType(Icon))),
    ).requestFocus();
    await p.pump();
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

  testWidgets('Buscar «cancion» lleva a «canción» en una nota larga sin '
      'encabezados, leyendo y sin pasar a Editar', (p) async {
    final c = await preparar(p, _ancha);
    await buscarEnBoveda(p, 'cancion');
    await abrirDesdeLista(p, 'larga');

    expect(c.notaSeleccionada!.id, 'larga');
    expect(c.notaSeleccionada!.encabezados, isEmpty);
    expect(c.modoEditor, ModoEditor.leer);
    expect(editor, findsNothing);
    // Está muy abajo: sin llevar la lectura hasta ella no se vería.
    esperarALaVista(p, 'larga', 'La canción del final.');
    expect(parrafo('La canción del final.').hitTestable(), findsOneWidget);
    expect(barra, findsOneWidget);
    expect(enBarra('1 de 3'), findsOneWidget);
    expect(enBarra('cancion'), findsOneWidget);
    // Señalada con un fondo y, por ser la actual, también con un contorno.
    expect(senaladas(p), (fondos: 1, contornos: 1));
    // En una tableta la lista sigue al lado, con su buscador: para leer, el
    // teclado se guarda igualmente.
    esperarTecladoCerrado(p);
    expect(p.takeException(), isNull);
  });

  testWidgets('«Siguiente» y «Anterior» recorren las coincidencias de la '
      'nota y dicen cuántas hay y en cuál se está', (p) async {
    final semantica = p.ensureSemantics();
    final c = await preparar(p, _ancha);
    await buscarEnBoveda(p, 'cancion');
    await abrirDesdeLista(p, 'larga');
    expect(enBarra('1 de 3'), findsOneWidget);

    await p.tap(siguiente);
    await p.pumpAndSettle();
    expect(enBarra('2 de 3'), findsOneWidget);
    esperarALaVista(p, 'larga', 'Otra CANCIÓN más.');
    // No solo con color: el lector de pantalla lo oye al cambiar.
    final anuncio = find.bySemanticsLabel('Coincidencia 2 de 3');
    expect(anuncio, findsOneWidget);
    expect(p.getSemantics(anuncio).flagsCollection.isLiveRegion, isTrue);

    await p.tap(siguiente);
    await p.pumpAndSettle();
    expect(enBarra('3 de 3'), findsOneWidget);
    esperarALaVista(p, 'larga', 'Y la última cancion.');

    // Tras la última se vuelve a la primera, y al revés.
    await p.tap(siguiente);
    await p.pumpAndSettle();
    expect(enBarra('1 de 3'), findsOneWidget);
    esperarALaVista(p, 'larga', 'La canción del final.');
    await p.tap(anterior);
    await p.pumpAndSettle();
    expect(enBarra('3 de 3'), findsOneWidget);
    esperarALaVista(p, 'larga', 'Y la última cancion.');

    // F3 y Mayús+F3 hacen lo mismo sin soltar el teclado.
    await pulsar(p, LogicalKeyboardKey.f3);
    expect(enBarra('1 de 3'), findsOneWidget);
    await pulsar(p, LogicalKeyboardKey.f3);
    expect(enBarra('2 de 3'), findsOneWidget);
    await pulsar(p, LogicalKeyboardKey.f3, mayus: true);
    expect(enBarra('1 de 3'), findsOneWidget);

    expect(c.modoEditor, ModoEditor.leer);
    expect(editor, findsNothing);
    expect(p.takeException(), isNull);
    semantica.dispose();
  });

  testWidgets(
    'En pantalla ancha, «Volver a resultados» lleva el foco a la nota en '
    'la lista, que sigue como estaba',
    (p) async {
      final c = await preparar(p, _ancha);
      await buscarEnBoveda(p, 'cancion');
      final desplazada = await abrirDesdeLista(p, 'larga');
      expect(desplazada, greaterThan(0));
      await p.tap(siguiente);
      await p.pumpAndSettle();

      await p.tap(volver);
      await p.pumpAndSettle();
      expect(focoDentroDe(fila('larga')), isTrue);
      expect(p.widget<TextField>(campoBoveda).controller!.text, 'cancion');
      expect(c.busqueda, 'cancion');
      expect(c.filtro, FiltroNotas.favoritas);
      expect(c.notaSeleccionada!.id, 'larga');
      expect(posicionLista(p).pixels, closeTo(desplazada, .5));
      expect(fila('ajena'), findsNothing);
      // La nota sigue donde se estaba leyendo.
      expect(c.modoEditor, ModoEditor.leer);
      expect(enBarra('2 de 3'), findsOneWidget);
      esperarALaVista(p, 'larga', 'Otra CANCIÓN más.');

      // Con la lista movida a otra parte, vuelve hasta la nota abierta.
      posicionLista(p).jumpTo(0);
      await p.pumpAndSettle();
      expect(fila('larga'), findsNothing);
      await p.tap(volver);
      await p.pumpAndSettle();
      expect(fila('larga').hitTestable(), findsOneWidget);
      expect(focoDentroDe(fila('larga')), isTrue);

      // Desde la fila, Intro vuelve a abrirla en la primera coincidencia.
      await pulsar(p, LogicalKeyboardKey.enter);
      expect(enBarra('1 de 3'), findsOneWidget);

      // Con la columna de la bóveda oculta, vuelve a mostrarse.
      await p.tap(find.byTooltip('Ocultar bóveda'));
      await p.pumpAndSettle();
      expect(panel, findsNothing);
      await p.tap(volver);
      await p.pumpAndSettle();
      expect(panel, findsOneWidget);
      expect(focoDentroDe(fila('larga')), isTrue);
      expect(p.widget<TextField>(campoBoveda).controller!.text, 'cancion');

      // Del modo sin distracciones se sale para que la lista se vea.
      await pulsar(p, LogicalKeyboardKey.keyF, control: true, mayus: true);
      expect(panel, findsNothing);
      await p.tap(volver);
      await p.pumpAndSettle();
      expect(panel, findsOneWidget);
      expect(focoDentroDe(fila('larga')), isTrue);

      // Si la lista ha cambiado entretanto, se vuelve a la de entonces.
      c.cambiarFiltro(FiltroNotas.todas);
      c.cambiarBusqueda('otra cosa');
      await p.pumpAndSettle();
      await p.tap(volver);
      await p.pumpAndSettle();
      expect(c.busqueda, 'cancion');
      expect(c.filtro, FiltroNotas.favoritas);
      expect(p.widget<TextField>(campoBoveda).controller!.text, 'cancion');
      expect(p.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.linux),
  );

  testWidgets(
    'En el móvil se llega a la coincidencia y se vuelve a la lista con la '
    'consulta, los filtros, la selección y el desplazamiento intactos, sin '
    'que se abra el teclado',
    (p) async {
      final c = await preparar(p, _movil);
      await buscarEnBoveda(p, 'cancion');
      // Al escribir la consulta sí está abierto: lo que sigue lo cierra.
      expect(p.testTextInput.isVisible, isTrue);
      final desplazada = await abrirDesdeLista(p, 'larga');
      expect(desplazada, greaterThan(0));

      expect(panel, findsNothing);
      expect(c.notaSeleccionada!.id, 'larga');
      expect(c.modoEditor, ModoEditor.leer);
      expect(editor, findsNothing);
      esperarALaVista(p, 'larga', 'La canción del final.');
      expect(enBarra('1 de 3'), findsOneWidget);
      expect(senaladas(p), (fondos: 1, contornos: 1));
      esperarTecladoCerrado(p);

      await p.tap(siguiente);
      await p.pumpAndSettle();
      expect(enBarra('2 de 3'), findsOneWidget);
      esperarALaVista(p, 'larga', 'Otra CANCIÓN más.');
      esperarTecladoCerrado(p);
      await p.tap(anterior);
      await p.pumpAndSettle();
      expect(enBarra('1 de 3'), findsOneWidget);
      esperarALaVista(p, 'larga', 'La canción del final.');
      esperarTecladoCerrado(p);

      await p.tap(volver);
      await p.pumpAndSettle();
      expect(panel, findsOneWidget);
      // La consulta y el filtro, en el estado y a la vista.
      expect(c.busqueda, 'cancion');
      expect(p.widget<TextField>(campoBoveda).controller!.text, 'cancion');
      expect(c.filtro, FiltroNotas.favoritas);
      expect(c.carpeta, isNull);
      expect(c.tag, isNull);
      expect(fila('ajena'), findsNothing);
      // La lista, donde se dejó, con la nota abierta señalada en ella.
      expect(posicionLista(p).pixels, closeTo(desplazada, .5));
      expect(c.notaSeleccionada!.id, 'larga');
      final titulo = find.descendant(
        of: fila('larga'),
        matching: find.text('Larga'),
      );
      expect(titulo.hitTestable(), findsOneWidget);
      expect(p.widget<Text>(titulo).style!.fontWeight, FontWeight.w600);
      expect(focoDentroDe(fila('larga')), isTrue);
      esperarTecladoCerrado(p);

      // Y de la lista se puede seguir con otro resultado.
      await p.tap(fila('n29'));
      await p.pumpAndSettle();
      expect(c.notaSeleccionada!.id, 'n29');
      expect(c.modoEditor, ModoEditor.leer);
      expect(enBarra('1 de 1'), findsOneWidget);
      esperarTecladoCerrado(p);
      expect(p.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets('En el móvil, «Buscar notas» abre la nota en la coincidencia sin '
      'teclado y se vuelve a sus resultados', (p) async {
    final c = await preparar(p, _movil);
    await p.tap(find.byKey(const Key('movil-buscar')));
    await p.pumpAndSettle();
    await p.enterText(campoPaleta, 'cancion del');
    await p.pumpAndSettle();
    expect(p.testTextInput.isVisible, isTrue);
    await p.tap(find.descendant(of: paleta, matching: find.text('Larga')));
    await p.pumpAndSettle();

    expect(paleta, findsNothing);
    expect(c.notaSeleccionada!.id, 'larga');
    expect(c.modoEditor, ModoEditor.leer);
    expect(editor, findsNothing);
    expect(find.byKey(const Key('buscar-en-nota')), findsNothing);
    esperarALaVista(p, 'larga', 'La canción del final.');
    expect(enBarra('1 de 1'), findsOneWidget);
    expect(senaladas(p), (fondos: 1, contornos: 1));
    esperarTecladoCerrado(p);

    // Vuelve a la paleta con lo buscado y la nota elegida, sin teclado.
    await p.tap(volver);
    await p.pumpAndSettle();
    expect(paleta, findsOneWidget);
    expect(p.widget<TextField>(campoPaleta).controller!.text, 'cancion del');
    final resultado = find.descendant(of: paleta, matching: find.text('Larga'));
    expect(resultado, findsOneWidget);
    esperarTecladoCerrado(p);
    await p.tap(resultado);
    await p.pumpAndSettle();
    expect(c.notaSeleccionada!.id, 'larga');
    expect(enBarra('1 de 1'), findsOneWidget);
    esperarTecladoCerrado(p);
    expect(p.takeException(), isNull);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('Con teclado, la apertura rápida encuentra «canción» al escribir '
      '«cancion» y al volver se sigue escribiendo en ella', (p) async {
    final c = await preparar(p, _ancha);
    await pulsar(p, LogicalKeyboardKey.keyP, control: true);
    await p.enterText(campoPaleta, 'cancion del final');
    await p.pumpAndSettle();
    await p.testTextInput.receiveAction(TextInputAction.done);
    await p.pumpAndSettle();
    expect(c.notaSeleccionada!.id, 'larga');
    expect(c.modoEditor, ModoEditor.leer);
    expect(enBarra('1 de 1'), findsOneWidget);
    esperarALaVista(p, 'larga', 'La canción del final.');

    await p.tap(volver);
    await p.pumpAndSettle();
    expect(paleta, findsOneWidget);
    final campo = p.widget<TextField>(campoPaleta).controller!;
    expect(campo.text, 'cancion del final');
    // Con el foco en el campo, las flechas e Intro siguen sirviendo.
    expect(
      FocusManager.instance.primaryFocus?.context
          ?.findAncestorWidgetOfExactType<EditableText>(),
      isNotNull,
    );
    await p.testTextInput.receiveAction(TextInputAction.done);
    await p.pumpAndSettle();
    expect(paleta, findsNothing);
    expect(enBarra('1 de 1'), findsOneWidget);

    // Escribiendo, la misma consulta deja lo hallado seleccionado.
    c.seleccionarNota('inicio');
    c.cambiarModoEditor(ModoEditor.editar);
    await p.pumpAndSettle();
    await pulsar(p, LogicalKeyboardKey.keyP, control: true);
    await p.enterText(campoPaleta, 'cancion del final');
    await p.pumpAndSettle();
    await p.testTextInput.receiveAction(TextInputAction.done);
    await p.pumpAndSettle();
    expect(c.notaSeleccionada!.id, 'larga');
    expect(c.modoEditor, ModoEditor.editar);
    expect(barra, findsNothing);
    final texto = p.widget<TextField>(editor).controller!;
    expect(texto.selection.textInside(texto.text), 'canción del final');
    expect(p.takeException(), isNull);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  testWidgets('En Editar y en Dividir la búsqueda sigue dejando el cursor en '
      'la coincidencia', (p) async {
    final c = await preparar(p, _ancha, modo: ModoEditor.editar);
    await buscarEnBoveda(p, 'cancion');
    await abrirDesdeLista(p, 'larga');
    expect(c.modoEditor, ModoEditor.editar);
    expect(barra, findsNothing);
    expect(
      p.widget<TextField>(editor).controller!.selection.baseOffset,
      _textoLargo.indexOf('canción'),
    );

    c.seleccionarNota('inicio');
    c.cambiarModoEditor(ModoEditor.dividir);
    await p.pumpAndSettle();
    await abrirDesdeLista(p, 'larga');
    expect(c.modoEditor, ModoEditor.dividir);
    expect(barra, findsNothing);
    expect(senaladas(p), (fondos: 0, contornos: 0));
    expect(
      p.widget<TextField>(editor).controller!.selection.baseOffset,
      _textoLargo.indexOf('canción'),
    );
    expect(p.takeException(), isNull);
  });

  testWidgets('La barra se cierra con su botón, con Escape y al dejar la '
      'nota o la lectura', (p) async {
    final c = await preparar(p, _ancha);
    await buscarEnBoveda(p, 'cancion');
    await abrirDesdeLista(p, 'larga');
    expect(barra, findsOneWidget);

    await p.tap(cerrar);
    await p.pumpAndSettle();
    expect(barra, findsNothing);
    expect(senaladas(p), (fondos: 0, contornos: 0));
    // Cerrarla no mueve la lectura ni cambia de modo.
    esperarALaVista(p, 'larga', 'La canción del final.');
    expect(c.modoEditor, ModoEditor.leer);

    await p.tap(fila('larga'));
    await p.pumpAndSettle();
    expect(barra, findsOneWidget);
    await enfocar(p, siguiente);
    await pulsar(p, LogicalKeyboardKey.escape);
    expect(barra, findsNothing);

    // Al ir a otra nota: de vuelta en esta ya no se señala nada.
    await p.tap(fila('larga'));
    await p.pumpAndSettle();
    expect(barra, findsOneWidget);
    c.seleccionarNota('inicio');
    await p.pumpAndSettle();
    expect(barra, findsNothing);
    c.seleccionarNota('larga');
    await p.pumpAndSettle();
    expect(barra, findsNothing);
    expect(senaladas(p), (fondos: 0, contornos: 0));

    // Al pasar a escribir.
    await p.tap(fila('larga'));
    await p.pumpAndSettle();
    expect(barra, findsOneWidget);
    c.cambiarModoEditor(ModoEditor.editar);
    await p.pumpAndSettle();
    expect(barra, findsNothing);
    c.cambiarModoEditor(ModoEditor.leer);
    await p.pumpAndSettle();
    expect(barra, findsNothing);
    expect(p.takeException(), isNull);
  });

  testWidgets(
    'Los controles de la barra tienen nombre y se alcanzan con el teclado',
    (p) async {
      final semantica = p.ensureSemantics();
      await preparar(p, _ancha);
      await buscarEnBoveda(p, 'cancion');
      await abrirDesdeLista(p, 'larga');

      // El nombre lo da el rótulo o, en los de solo icono, su descripción.
      for (final (control, nombre) in [
        (volver, 'Volver a resultados'),
        (anterior, 'Coincidencia anterior'),
        (siguiente, 'Coincidencia siguiente'),
        (cerrar, 'Cerrar búsqueda'),
      ]) {
        expect(
          find.descendant(of: barra, matching: control),
          findsOneWidget,
          reason: nombre,
        );
        final nodo = p.getSemantics(control);
        expect([nodo.label, nodo.tooltip], contains(nombre));
        expect(nodo.flagsCollection.isButton, isTrue, reason: nombre);
        expect(
          nodo.getSemanticsData().hasAction(SemanticsAction.tap),
          isTrue,
          reason: nombre,
        );
      }

      // Con el tabulador se pasa de un control al siguiente, en su orden.
      await enfocar(p, volver);
      expect(focoDentroDe(volver), isTrue);
      await pulsar(p, LogicalKeyboardKey.tab);
      expect(focoDentroDe(anterior), isTrue);
      await pulsar(p, LogicalKeyboardKey.tab);
      expect(focoDentroDe(siguiente), isTrue);
      await pulsar(p, LogicalKeyboardKey.enter);
      expect(enBarra('2 de 3'), findsOneWidget);
      await pulsar(p, LogicalKeyboardKey.tab);
      expect(focoDentroDe(cerrar), isTrue);
      await pulsar(p, LogicalKeyboardKey.enter);
      expect(barra, findsNothing);
      expect(p.takeException(), isNull);
      semantica.dispose();
    },
    variant: TargetPlatformVariant.only(TargetPlatform.linux),
  );

  testWidgets('Se señala lo que se lee: tablas y código sí; notas '
      'incrustadas y direcciones de enlace, no', (p) async {
    final c = await preparar(
      p,
      _ancha,
      otras: [
        _nota(
          'mixta',
          'Mixta',
          'Una canción al principio.\n\n'
              '| Título | Autor |\n|---|---|\n| Canción triste | Ana |\n\n'
              '```\ncancion = 1\n```\n\n'
              'Ver [la letra](https://ejemplo.com/cancion.html).\n\n'
              '![[Nota 00]]',
          fecha: DateTime(2026, 7),
        ),
        _nota(
          'enlace',
          'Enlace',
          'Solo [la letra](https://ejemplo.com/cancion.html).',
          fecha: DateTime(2026, 8),
        ),
      ],
    );
    await buscarEnBoveda(p, 'cancion');
    await abrirDesdeLista(p, 'mixta');
    expect(c.notaSeleccionada!.id, 'mixta');
    // La nota incrustada se lee, pero lo suyo no cuenta como de esta.
    expect(
      find.descendant(
        of: find.byType(CuerpoLectura),
        matching: find.textContaining('la número 0', findRichText: true),
      ),
      findsOneWidget,
    );
    expect(enBarra('1 de 3'), findsOneWidget);
    expect(senaladas(p), (fondos: 3, contornos: 1));

    // Solo está en una dirección, que no se lee: se dice y no hay adónde ir.
    await abrirDesdeLista(p, 'enlace');
    expect(c.notaSeleccionada!.id, 'enlace');
    expect(c.modoEditor, ModoEditor.leer);
    expect(enBarra('Sin coincidencias en la lectura'), findsOneWidget);
    expect(p.widget<IconButton>(siguiente).onPressed, isNull);
    expect(p.widget<IconButton>(anterior).onPressed, isNull);
    expect(senaladas(p), (fondos: 0, contornos: 0));
    expect(p.takeException(), isNull);
  });
}
