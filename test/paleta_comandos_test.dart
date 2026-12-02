// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/aplicacion_notekat.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';
import 'package:notekat/interfaz/componentes/apertura_rapida.dart';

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
    final c = ControladorBoveda(
      RepositorioMemoria(),
      reloj: () => DateTime(2026, 3, 9, 8, 30),
    );
    await c.inicializar();
    addTearDown(c.dispose);
    await p.pumpWidget(AplicacionNotekat(controller: c));
    await p.pumpAndSettle();
    return c;
  }

  Future<void> atajo(WidgetTester p, {bool mayus = false}) async {
    await p.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    if (mayus) await p.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await p.sendKeyEvent(LogicalKeyboardKey.keyP);
    if (mayus) await p.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await p.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await p.pumpAndSettle();
  }

  final campo = find.byKey(const Key('apertura-rapida'));
  String escrito(WidgetTester p) => p.widget<TextField>(campo).controller!.text;

  testWidgets('Ctrl+Mayús+P abre los comandos y Intro ejecuta el elegido', (
    p,
  ) async {
    final c = await preparar(p);
    await atajo(p, mayus: true);
    expect(find.byType(AperturaRapida), findsOneWidget);
    expect(escrito(p), '>');
    expect(find.text('¿Qué quieres hacer?'), findsOneWidget);
    expect(find.text('Nueva nota'), findsWidgets);

    // Sin acentos ni mayúsculas, y por palabras sueltas.
    await p.enterText(campo, '>apariencia oscura');
    await p.pumpAndSettle();
    expect(find.text('Cambiar a apariencia oscura'), findsOneWidget);
    expect(find.text('Nueva nota'), findsNothing);
    expect(c.modoOscuro, isFalse);
    await p.testTextInput.receiveAction(TextInputAction.done);
    await p.pumpAndSettle();
    expect(find.byType(AperturaRapida), findsNothing);
    expect(c.modoOscuro, isTrue);
    expect(p.takeException(), isNull);
  });

  testWidgets('Al escribir «>» en la apertura rápida se buscan comandos', (
    p,
  ) async {
    final c = await preparar(p);
    c.crearNota(titulo: 'Receta de pan');
    await p.pumpAndSettle();
    await atajo(p);
    expect(escrito(p), isEmpty);
    expect(find.text('¿Qué idea estás buscando?'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(AperturaRapida),
        matching: find.text('Receta de pan'),
      ),
      findsOneWidget,
    );

    await p.enterText(campo, '>zzz');
    await p.pumpAndSettle();
    expect(find.text('No hay ningún comando con ese nombre.'), findsOneWidget);

    // El botón entra y sale de los comandos sin teclear el signo.
    await p.tap(find.byKey(const Key('alternar-comandos')));
    await p.pumpAndSettle();
    expect(escrito(p), isEmpty);
    await p.tap(find.byKey(const Key('alternar-comandos')));
    await p.pumpAndSettle();
    expect(escrito(p), '>');

    // Con las flechas se elige y con un clic también se ejecuta.
    await p.enterText(campo, '>nota de hoy');
    await p.pumpAndSettle();
    await p.tap(
      find.descendant(
        of: find.byType(AperturaRapida),
        matching: find.text('Nota de hoy'),
      ),
    );
    await p.pumpAndSettle();
    expect(find.byType(AperturaRapida), findsNothing);
    expect(c.notaSeleccionada!.titulo, '2026-03-09');
    expect(p.takeException(), isNull);
  });

  testWidgets('Los comandos dependen de lo que hay a la vista', (p) async {
    final c = await preparar(p);
    final nota = c.crearNota(titulo: 'Borrador');
    await p.pumpAndSettle();
    await atajo(p, mayus: true);
    await p.enterText(campo, '>renombrar');
    await p.pumpAndSettle();
    expect(find.text('Renombrar nota'), findsOneWidget);

    // Fuera de las notas no se ofrece lo que actúa sobre la abierta.
    await p.enterText(campo, '>tareas');
    await p.pumpAndSettle();
    await p.testTextInput.receiveAction(TextInputAction.done);
    await p.pumpAndSettle();
    await atajo(p, mayus: true);
    await p.enterText(campo, '>renombrar');
    await p.pumpAndSettle();
    expect(find.text('Renombrar nota'), findsNothing);
    await p.enterText(campo, '>notas');
    await p.pumpAndSettle();
    await p.testTextInput.receiveAction(TextInputAction.done);
    await p.pumpAndSettle();

    await atajo(p, mayus: true);
    await p.enterText(campo, '>favoritas');
    await p.pumpAndSettle();
    expect(find.text('Añadir a favoritas'), findsOneWidget);
    await p.testTextInput.receiveAction(TextInputAction.done);
    await p.pumpAndSettle();
    expect(c.notaPorId(nota.id)!.favorita, isTrue);

    await atajo(p, mayus: true);
    await p.enterText(campo, '>favoritas');
    await p.pumpAndSettle();
    expect(find.text('Quitar de favoritas'), findsOneWidget);
    expect(find.text('Añadir a favoritas'), findsNothing);

    // Leer no se propone cuando ya se está leyendo.
    await p.enterText(campo, '>leer');
    await p.pumpAndSettle();
    await p.testTextInput.receiveAction(TextInputAction.done);
    await p.pumpAndSettle();
    expect(c.modoEditor, ModoEditor.leer);
    await atajo(p, mayus: true);
    await p.enterText(campo, '>leer');
    await p.pumpAndSettle();
    expect(find.text('No hay ningún comando con ese nombre.'), findsOneWidget);
    expect(p.takeException(), isNull);
  });

  testWidgets('Una nota hallada por su contenido se abre en el pasaje', (
    p,
  ) async {
    final c = await preparar(p);
    final relleno = List.generate(80, (i) => 'Línea $i de relleno.').join('\n');
    final larga = c.crearNota(
      titulo: 'Cuaderno',
      contenido: '$relleno\nAquí está la aguja escondida.\n$relleno',
    );
    c.crearNota(titulo: 'Otra', contenido: 'Sin nada.');
    await p.pumpAndSettle();
    expect(c.notaSeleccionada!.titulo, 'Otra');

    await atajo(p);
    await p.enterText(campo, 'aguja');
    await p.pumpAndSettle();
    expect(find.textContaining('aguja escondida'), findsOneWidget);
    await p.testTextInput.receiveAction(TextInputAction.done);
    await p.pumpAndSettle();

    expect(c.notaSeleccionada!.id, larga.id);
    final buscador = p.widget<TextField>(
      find.byKey(const Key('buscar-en-nota')),
    );
    expect(buscador.controller!.text, 'aguja');
    final editor = p.widget<TextField>(
      find.byKey(const Key('markdown-editor')),
    );
    final seleccion = editor.controller!.selection;
    expect(seleccion.textInside(editor.controller!.text), 'aguja');

    // Hallada por el título, se abre sin buscar nada dentro.
    await p.sendKeyEvent(LogicalKeyboardKey.escape);
    await p.pumpAndSettle();
    await atajo(p);
    await p.enterText(campo, 'otra');
    await p.pumpAndSettle();
    await p.testTextInput.receiveAction(TextInputAction.done);
    await p.pumpAndSettle();
    expect(c.notaSeleccionada!.titulo, 'Otra');
    expect(find.byKey(const Key('buscar-en-nota')), findsNothing);
    expect(p.takeException(), isNull);
  });

  testWidgets('Los atajos responden aunque nada tenga el foco', (p) async {
    final c = await preparar(p);
    c.crearNota(titulo: 'Lectura', contenido: 'Solo para leer.');
    c.cambiarModoEditor(ModoEditor.leer);
    await p.pumpAndSettle();
    // Como al pulsar fuera de un texto en el escritorio: nada queda enfocado.
    FocusManager.instance.primaryFocus?.unfocus();
    await p.pumpAndSettle();

    await atajo(p);
    expect(find.byType(AperturaRapida), findsOneWidget);
    // Con la paleta abierta, el atajo no abre otra encima.
    await atajo(p);
    expect(find.byType(AperturaRapida), findsOneWidget);
    await p.sendKeyEvent(LogicalKeyboardKey.escape);
    await p.pumpAndSettle();
    expect(find.byType(AperturaRapida), findsNothing);

    FocusManager.instance.primaryFocus?.unfocus();
    await p.pumpAndSettle();
    await atajo(p, mayus: true);
    expect(find.byType(AperturaRapida), findsOneWidget);
    expect(escrito(p), '>');
    await p.sendKeyEvent(LogicalKeyboardKey.escape);
    await p.pumpAndSettle();

    // Ctrl+N crea una nota también sin foco, y una sola.
    FocusManager.instance.primaryFocus?.unfocus();
    await p.pumpAndSettle();
    final antes = c.notasActivas.length;
    await p.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await p.sendKeyEvent(LogicalKeyboardKey.keyN);
    await p.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await p.pumpAndSettle();
    expect(c.notasActivas, hasLength(antes + 1));
    // Con el foco ya en el editor, el atajo tampoco se duplica.
    await p.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await p.sendKeyEvent(LogicalKeyboardKey.keyN);
    await p.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await p.pumpAndSettle();
    expect(c.notasActivas, hasLength(antes + 2));
    expect(p.takeException(), isNull);
  });

  testWidgets('En el móvil la paleta cabe y el botón abre los comandos', (
    p,
  ) async {
    await preparar(p, tamano: const Size(390, 844));
    await p.tap(find.byIcon(Icons.search_rounded).first);
    await p.pumpAndSettle();
    expect(find.byType(AperturaRapida), findsOneWidget);
    await p.tap(find.byKey(const Key('alternar-comandos')));
    await p.pumpAndSettle();
    expect(find.text('Nueva nota'), findsWidgets);
    expect(p.takeException(), isNull);
  });
}
