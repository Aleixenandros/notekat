// DIS-02: la vista dividida con una cabecera común y sus dos mitades
// rotuladas, a los tamaños de un portátil y de un monitor.
// ignore_for_file: deprecated_member_use
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/aplicacion_notekat.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';
import 'package:notekat/interfaz/componentes/editor_nota.dart';
import 'package:notekat/interfaz/componentes/lectura_markdown.dart';

import 'soporte/repositorio_memoria.dart';

/// Con la letra de 30 puntos de la lectura ocupa dos líneas en cada mitad.
const titulo = 'Calendario de la versión de otoño';
const carpeta = 'Proyectos/Lanzamientos';
const apartados = 80;
final contenido = [
  'Resumen del plan.\n',
  // Una tabla más ancha que su mitad.
  '| Tarea | Responsable | Fecha prevista | Estado | Observaciones |\n'
      '|---|---|---|---|---|\n'
      '| Preparar la nota de la versión | Ana | 12 de octubre | En curso | '
      'Falta revisar las capturas |\n'
      '| Avisar a la lista de correo | Luis | 15 de octubre | Pendiente | '
      'Esperar a la publicación |\n',
  for (var i = 1; i <= apartados; i++)
    '## Apartado $i\n\nTexto del apartado $i, con una línea algo más larga '
        'para que pase al renglón siguiente en cada mitad.\n',
].join('\n');

/// Los tamaños de la validación y, con cada uno, la altura que le quedaba
/// al texto de esta nota al abrirla dividida cuando el título se repetía
/// en las dos mitades (medida antes de DIS-02).
const tamanos = [(Size(1280, 720), 376.0), (Size(1440, 900), 592.0)];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await GestorIdiomas.instancia.cargar();
    // Con la letra de la aplicación, los renglones miden lo que en pantalla.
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

  final campo = find.byKey(const Key('markdown-editor'));
  final lectura = find.byType(CuerpoLectura);
  final herramientas = find.byKey(const Key('herramientas-nota'));
  final mitadMarkdown = find.byKey(const Key('mitad-markdown'));
  final mitadLectura = find.byKey(const Key('mitad-vista-previa'));
  final rotuloMarkdown = find.byKey(const Key('rotulo-mitad-markdown'));
  final rotuloLectura = find.byKey(const Key('rotulo-mitad-vista-previa'));
  final favorita = find.byTooltip('Añadir a favoritas');
  final enEditor = find.descendant(
    of: find.byType(EditorNota),
    matching: find.text(titulo),
  );

  Future<ControladorBoveda> preparar(
    WidgetTester p,
    Size tamano, {
    ModoEditor modo = ModoEditor.dividir,
  }) async {
    p.view.devicePixelRatio = 1;
    p.view.physicalSize = tamano;
    addTearDown(p.view.reset);
    GestorIdiomas.instancia.actual = 'es';
    final c = ControladorBoveda(RepositorioMemoria());
    await c.inicializar();
    addTearDown(c.dispose);
    c.anadirCarpeta(carpeta);
    c.crearNota(titulo: titulo, contenido: contenido, enCarpeta: carpeta);
    c.cambiarModoEditor(modo);
    await p.pumpWidget(AplicacionNotekat(controller: c));
    await p.pumpAndSettle();
    return c;
  }

  /// Lo que se ve de la zona que se desplaza alrededor de [dentro].
  Rect vista(WidgetTester p, Finder dentro) => p.getRect(
    find.ancestor(of: dentro, matching: find.byType(Scrollable)).first,
  );

  ScrollPosition posicion(WidgetTester p, Finder dentro) =>
      Scrollable.of(p.element(dentro)).position;

  /// El apartado al que pertenece el renglón más alto que se ve al escribir.
  int apartadoAlEscribir(WidgetTester p) {
    final editable = p.state<EditableTextState>(
      find.descendant(of: campo, matching: find.byType(EditableText)),
    );
    final arriba = editable.renderEditable.getPositionForPoint(
      vista(p, campo).topLeft + const Offset(40, 3),
    );
    final visto = editable.textEditingValue.text.substring(0, arriba.offset);
    final ultimo = RegExp(r'## Apartado (\d+)').allMatches(visto).lastOrNull;
    return ultimo == null ? 0 : int.parse(ultimo.group(1)!);
  }

  /// El renglón que empieza en lo alto de lo que se ve al escribir y cuánto
  /// asoma por arriba.
  (TextPosition, double) renglonArriba(WidgetTester p) {
    final render = p
        .state<EditableTextState>(
          find.descendant(of: campo, matching: find.byType(EditableText)),
        )
        .renderEditable;
    final zona = vista(p, campo);
    final renglon = render.getPositionForPoint(
      Offset(render.localToGlobal(Offset.zero).dx, zona.top),
    );
    final cursor = render.localToGlobal(
      render.getLocalRectForCaret(renglon).topLeft,
    );
    return (renglon, zona.top - cursor.dy);
  }

  /// Cuánto asoma por arriba el renglón de [posicion].
  double alturaDe(WidgetTester p, TextPosition posicion) {
    final render = p
        .state<EditableTextState>(
          find.descendant(of: campo, matching: find.byType(EditableText)),
        )
        .renderEditable;
    return vista(p, campo).top -
        render.localToGlobal(render.getLocalRectForCaret(posicion).topLeft).dy;
  }

  /// El apartado cuyo encabezado es el último que queda por encima de lo
  /// que se ve al leer.
  int apartadoAlLeer(WidgetTester p) {
    final arriba = vista(p, lectura).top + 3;
    var apartado = 0;
    for (final parrafo
        in find
            .descendant(of: lectura, matching: find.byType(RichText))
            .evaluate()) {
      final hallado = RegExp(r'^Apartado (\d+)$')
          .firstMatch((parrafo.widget as RichText).text.toPlainText());
      if (hallado == null) continue;
      final caja = parrafo.renderObject! as RenderBox;
      if (caja.localToGlobal(Offset.zero).dy > arriba) break;
      apartado = int.parse(hallado.group(1)!);
    }
    return apartado;
  }

  Future<void> cambiar(
    WidgetTester p,
    ControladorBoveda c,
    ModoEditor modo,
  ) async {
    c.cambiarModoEditor(modo);
    await p.pumpAndSettle();
  }

  for (final (tamano, alturaAnterior) in tamanos) {
    final medida = '${tamano.width.toInt()} × ${tamano.height.toInt()}';

    testWidgets('Dividir enseña una sola cabecera con título, ruta y '
        'favorita: $medida', (p) async {
      final c = await preparar(p, tamano);
      // Un solo título y una sola favorita, sobre las dos mitades.
      expect(favorita, findsOneWidget);
      expect(enEditor, findsOneWidget);
      for (final parte in [
        find.text(titulo),
        find.text('Proyectos › Lanzamientos'),
        favorita,
      ]) {
        expect(
          find.descendant(of: herramientas, matching: parte),
          findsOneWidget,
        );
      }
      final cabecera = p.getRect(herramientas);
      expect(cabecera.bottom, lessThanOrEqualTo(p.getRect(mitadMarkdown).top));
      expect(p.getRect(enEditor).width, greaterThan(160));

      // Cada mitad dice lo que es, encima de su texto.
      for (final (mitad, rotulo, nombre, texto) in [
        (mitadMarkdown, rotuloMarkdown, 'Markdown', campo),
        (mitadLectura, rotuloLectura, 'Vista previa', lectura),
      ]) {
        expect(
          find.descendant(of: rotulo, matching: find.text(nombre)),
          findsOneWidget,
        );
        final zona = p.getRect(mitad);
        expect(zona.contains(p.getRect(rotulo).center), isTrue);
        expect(
          p.getRect(rotulo).bottom,
          lessThanOrEqualTo(vista(p, texto).top),
        );
        expect(find.descendant(of: mitad, matching: texto), findsOneWidget);
        expect(find.descendant(of: mitad, matching: favorita), findsNothing);
      }
      expect(
        p.getRect(mitadMarkdown).right,
        lessThanOrEqualTo(p.getRect(mitadLectura).left),
      );

      // El texto empieza a la misma altura en las dos y casi arriba del
      // todo: antes le precedían 124 puntos de título en cada mitad.
      expect(p.getRect(lectura).top, closeTo(p.getRect(campo).top, 1));
      final mitad = p.getRect(mitadMarkdown);
      expect(p.getRect(campo).top - mitad.top, lessThanOrEqualTo(48));
      expect(vista(p, campo).height, greaterThanOrEqualTo(mitad.height - 30));
      expect(cabecera.height, lessThanOrEqualTo(80));
      for (final texto in [campo, lectura]) {
        expect(
          vista(p, texto).bottom - p.getRect(texto).top,
          greaterThanOrEqualTo(alturaAnterior + 60),
        );
      }
      // El título cabe entero: no hace falta leerlo aparte.
      expect(
        find.descendant(of: herramientas, matching: find.byTooltip(titulo)),
        findsNothing,
      );

      // La favorita y el título siguen siendo los de la nota.
      await p.tap(favorita);
      await p.pumpAndSettle();
      expect(c.notaSeleccionada!.favorita, isTrue);
      expect(find.byTooltip('Quitar de favoritas'), findsOneWidget);
      expect(favorita, findsNothing);
      await p.tap(enEditor);
      await p.pumpAndSettle();
      expect(find.text('Renombrar nota'), findsOneWidget);
      await p.tap(find.text('Cancelar'));
      await p.pumpAndSettle();
      expect(p.takeException(), isNull);

      // Uno que no cabe en dos líneas se corta y se lee entero al pasar el
      // ratón, sin que la cabecera crezca más.
      final largo = List.filled(12, 'Un título larguísimo').join(' ');
      c.renombrarNota(c.notaSeleccionada!.id, largo);
      await p.pumpAndSettle();
      expect(
        find.descendant(of: herramientas, matching: find.byTooltip(largo)),
        findsOneWidget,
      );
      expect(p.getSize(herramientas).height, lessThanOrEqualTo(80));
      expect(p.getRect(lectura).top, closeTo(p.getRect(campo).top, 1));
      expect(p.takeException(), isNull);
    });

    testWidgets('El rótulo de la mitad con el foco se distingue: $medida', (
      p,
    ) async {
      final semantica = p.ensureSemantics();
      await preparar(p, tamano);
      bool gruesa(Finder rotulo) =>
          p
              .widget<Text>(
                find.descendant(of: rotulo, matching: find.byType(Text)),
              )
              .style!
              .fontWeight ==
          FontWeight.w700;
      // La raya de debajo: no se distingue solo por el color de la letra.
      bool rayada(Finder rotulo) => find
          .descendant(
            of: rotulo,
            matching: find.byKey(const Key('raya-mitad-activa')),
          )
          .evaluate()
          .isNotEmpty;
      String dicho(Finder rotulo) => p.getSemantics(rotulo).label;
      void comprobar({required bool markdown, required bool vistaPrevia}) {
        for (final (rotulo, nombre, activa) in [
          (rotuloMarkdown, 'Markdown', markdown),
          (rotuloLectura, 'Vista previa', vistaPrevia),
        ]) {
          expect(gruesa(rotulo), activa, reason: nombre);
          expect(rayada(rotulo), activa, reason: nombre);
          expect(
            dicho(rotulo),
            activa ? '$nombre, panel activo' : nombre,
            reason: nombre,
          );
        }
      }

      comprobar(markdown: false, vistaPrevia: false);
      // El campo es tan alto como el texto: se pulsa en lo que se ve.
      final enTexto = vista(p, campo).center;
      await p.tapAt(enTexto);
      await p.pumpAndSettle();
      comprobar(markdown: true, vistaPrevia: false);
      // Al pulsar en la lectura, el foco pasa a ella.
      final raton = await p.createGesture(kind: PointerDeviceKind.mouse);
      await raton.down(
        p.getCenter(
          find.descendant(
            of: lectura,
            matching: find.text('Resumen del plan.', findRichText: true),
          ),
        ),
      );
      await raton.up();
      await p.pumpAndSettle();
      comprobar(markdown: false, vistaPrevia: true);
      await p.tapAt(enTexto);
      await p.pumpAndSettle();
      comprobar(markdown: true, vistaPrevia: false);

      // Al dividir con el cursor ya en el texto, se sabe desde el principio.
      final c = p.widget<EditorNota>(find.byType(EditorNota)).controller;
      await cambiar(p, c, ModoEditor.editar);
      expect(rotuloMarkdown, findsNothing);
      await cambiar(p, c, ModoEditor.dividir);
      comprobar(markdown: true, vistaPrevia: false);
      expect(p.takeException(), isNull);
      semantica.dispose();
    });

    testWidgets('Cambiar de modo conserva el sitio: $medida', (p) async {
      final c = await preparar(p, tamano);
      final escrito = posicion(p, campo);
      escrito.jumpTo(escrito.maxScrollExtent * .5);
      await p.pumpAndSettle();
      final alEscribir = apartadoAlEscribir(p);
      final alLeer = apartadoAlLeer(p);
      expect(alEscribir, inInclusiveRange(30, 50));
      expect(alLeer, inInclusiveRange(30, 50));

      // De dividir a leer y a escribir se sigue en el mismo apartado, y de
      // vuelta, cada mitad queda justo donde estaba.
      final (renglon, asoma) = renglonArriba(p);
      final pixeles = (escrito.pixels, posicion(p, lectura).pixels);
      await cambiar(p, c, ModoEditor.leer);
      expect(apartadoAlLeer(p), closeTo(alLeer, 2));
      // Sin moverse, entre escribir y dividir es el mismo renglón, al punto.
      for (var vuelta = 0; vuelta < 3; vuelta++) {
        await cambiar(p, c, ModoEditor.editar);
        expect(apartadoAlEscribir(p), alEscribir);
        expect(alturaDe(p, renglon), closeTo(asoma, .5));
        await cambiar(p, c, ModoEditor.dividir);
        expect(alturaDe(p, renglon), closeTo(asoma, .5));
        expect(posicion(p, campo).pixels, closeTo(pixeles.$1, .5));
        expect(posicion(p, lectura).pixels, closeTo(pixeles.$2, 1));
      }

      // También tras desplazarse al escribir, ya sin lo anotado antes.
      await cambiar(p, c, ModoEditor.editar);
      final solo = posicion(p, campo);
      solo.jumpTo(solo.pixels + 777);
      await p.pumpAndSettle();
      final (otro, otroAsoma) = renglonArriba(p);
      expect(otro.offset, greaterThan(renglon.offset));
      await cambiar(p, c, ModoEditor.dividir);
      expect(alturaDe(p, otro), closeTo(otroAsoma, .5));
      await cambiar(p, c, ModoEditor.editar);
      expect(alturaDe(p, otro), closeTo(otroAsoma, .5));
      expect(posicion(p, campo).pixels, closeTo(solo.pixels, .5));

      // Al estrecharse la ventana la vista dividida deja de caber y se
      // escribe a todo lo ancho; al ensancharla, vuelve. El renglón, el mismo.
      await cambiar(p, c, ModoEditor.dividir);
      for (var vuelta = 0; vuelta < 2; vuelta++) {
        p.view.physicalSize = Size(900, tamano.height);
        await p.pumpAndSettle();
        expect(c.modoEditor, ModoEditor.dividir);
        expect(rotuloMarkdown, findsNothing);
        expect(lectura, findsNothing);
        expect(alturaDe(p, otro), closeTo(otroAsoma, .5));
        p.view.physicalSize = tamano;
        await p.pumpAndSettle();
        expect(rotuloMarkdown, findsOneWidget);
        expect(alturaDe(p, otro), closeTo(otroAsoma, .5));
      }

      // Lo que se avanza leyendo también se conserva al escribir.
      await cambiar(p, c, ModoEditor.leer);
      final leido = posicion(p, lectura);
      leido.jumpTo(leido.maxScrollExtent * .8);
      await p.pumpAndSettle();
      final lejos = apartadoAlLeer(p);
      expect(lejos, inInclusiveRange(58, 72));
      await cambiar(p, c, ModoEditor.editar);
      expect(apartadoAlEscribir(p), closeTo(lejos, 3));
      await cambiar(p, c, ModoEditor.dividir);
      expect(apartadoAlEscribir(p), closeTo(lejos, 3));
      expect(apartadoAlLeer(p), closeTo(lejos, 3));

      // Desde el principio se sigue en el principio, con el título a la vista.
      posicion(p, campo).jumpTo(0);
      await p.pumpAndSettle();
      for (final modo in [
        ModoEditor.editar,
        ModoEditor.leer,
        ModoEditor.dividir,
      ]) {
        await cambiar(p, c, modo);
        expect(enEditor.hitTestable(), findsOneWidget, reason: modo.name);
        if (modo != ModoEditor.leer) expect(posicion(p, campo).pixels, 0);
        if (modo != ModoEditor.editar) expect(posicion(p, lectura).pixels, 0);
      }
      expect(p.takeException(), isNull);
    });

    testWidgets('Las mitades se acompañan y los paneles se pliegan sin '
        'desbordes: $medida', (p) async {
      await preparar(p, tamano);
      final escrito = posicion(p, campo);
      final leido = posicion(p, lectura);
      expect(escrito, isNot(same(leido)));
      escrito.jumpTo(escrito.maxScrollExtent / 2);
      await p.pump();
      expect(leido.pixels, closeTo(leido.maxScrollExtent / 2, 1));
      leido.jumpTo(leido.maxScrollExtent);
      await p.pump();
      expect(escrito.pixels, closeTo(escrito.maxScrollExtent, 1));
      leido.jumpTo(0);
      await p.pumpAndSettle();
      expect(escrito.pixels, 0);

      // Al plegar la columna de notas y la de detalles sigue habiendo una
      // cabecera, dos mitades rotuladas y la tabla ancha en la suya.
      Future<void> comprobar(String donde) async {
        await p.pumpAndSettle();
        expect(p.takeException(), isNull, reason: donde);
        expect(favorita, findsOneWidget, reason: donde);
        expect(enEditor, findsOneWidget, reason: donde);
        expect(rotuloMarkdown, findsOneWidget, reason: donde);
        expect(rotuloLectura, findsOneWidget, reason: donde);
        final tabla = find.descendant(
          of: mitadLectura,
          matching: find.byType(Table),
        );
        expect(tabla, findsOneWidget, reason: donde);
        expect(
          p.getRect(tabla).left,
          greaterThanOrEqualTo(p.getRect(mitadLectura).left),
          reason: donde,
        );
        expect(
          p.getRect(lectura).top,
          closeTo(p.getRect(campo).top, 1),
          reason: donde,
        );
      }

      await comprobar('todo a la vista');
      final ancho = p.getSize(find.byType(EditorNota)).width;
      await p.tap(find.byTooltip('Ocultar detalles'));
      await comprobar('sin detalles');
      expect(p.getSize(find.byType(EditorNota)).width, greaterThan(ancho));
      await p.tap(find.byTooltip('Ocultar bóveda'));
      await comprobar('sin detalles ni bóveda');
      await p.tap(find.byTooltip('Mostrar detalles'));
      await comprobar('sin bóveda');
      await p.tap(find.byTooltip('Mostrar bóveda'));
      await comprobar('de nuevo todo');
      expect(p.getSize(find.byType(EditorNota)).width, ancho);
    });

    testWidgets('Editar y Leer conservan el título en su texto: $medida', (
      p,
    ) async {
      final c = await preparar(p, tamano, modo: ModoEditor.editar);
      final grande = find.byWidgetPredicate(
        (w) => w is Text && w.data == titulo && w.style?.fontSize == 30,
      );
      for (final (modo, texto) in [
        (ModoEditor.editar, campo),
        (ModoEditor.leer, lectura),
      ]) {
        await cambiar(p, c, modo);
        expect(grande, findsOneWidget, reason: modo.name);
        expect(enEditor, findsOneWidget, reason: modo.name);
        expect(favorita, findsOneWidget, reason: modo.name);
        // Sigue desplazándose con el texto, fuera de las herramientas.
        expect(
          find.descendant(of: herramientas, matching: find.text(titulo)),
          findsNothing,
          reason: modo.name,
        );
        expect(
          p.getRect(grande).top,
          greaterThan(vista(p, texto).top),
          reason: modo.name,
        );
        expect(rotuloMarkdown, findsNothing, reason: modo.name);
        expect(rotuloLectura, findsNothing, reason: modo.name);
        expect(p.getSize(herramientas).height, 66, reason: modo.name);
      }
      expect(p.takeException(), isNull);
    });
  }
}
