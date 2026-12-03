// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/aplicacion_notekat.dart';
import 'package:notekat/dominio/boveda.dart';
import 'package:notekat/dominio/nota.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';
import 'package:notekat/interfaz/componentes/apertura_rapida.dart';
import 'package:notekat/interfaz/componentes/pestanas_notas.dart';

import 'soporte/repositorio_memoria.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GestorIdiomas.instancia.cargar());

  final parrafo = List.filled(60, 'palabras de una nota larga').join(' ');

  Future<ControladorBoveda> preparar(
    WidgetTester p, {
    Size ventana = const Size(2000, 1000),
    Map<String, Object?> preferencias = const {},
    ModoEditor modo = ModoEditor.leer,
    String idioma = 'es',
  }) async {
    p.view.devicePixelRatio = 1;
    p.view.physicalSize = ventana;
    addTearDown(p.view.reset);
    GestorIdiomas.instancia.actual = idioma;
    addTearDown(() => GestorIdiomas.instancia.actual = 'es');
    final repositorio = RepositorioMemoria()
      ..guardada = Boveda(
        notas: [
          Nota(
            id: 'larga',
            titulo: 'Larga',
            contenido: '$parrafo\n\nSegundo párrafo.',
            creadaEl: DateTime(2026),
            modificadaEl: DateTime(2026),
          ),
        ],
        preferencias: {...preferencias},
        idSeleccionada: 'larga',
      );
    final c = ControladorBoveda(repositorio);
    await c.inicializar();
    c.cambiarModoEditor(modo);
    addTearDown(c.dispose);
    await p.pumpWidget(AplicacionNotekat(controller: c));
    await p.pumpAndSettle();
    return c;
  }

  /// Por cuánto se multiplica el texto donde está [donde], en tanto por ciento.
  double escala(WidgetTester p, Finder donde) =>
      MediaQuery.textScalerOf(p.element(donde)).scale(100);

  final lectura = find.byKey(const PageStorageKey('preview-larga'));
  final editor = find.byKey(const Key('markdown-editor'));
  final columnaEdicion = find.byKey(const ValueKey('edicion-larga'));
  final segundo = find.textContaining('Segundo párrafo', findRichText: true);

  /// Ancho de la columna de lectura: el del párrafo que la llena.
  double lineaLectura(WidgetTester p) =>
      p.getSize(find.textContaining(parrafo, findRichText: true).last).width;

  test('El tamaño va por escalones y la línea se mide en letras', () async {
    final c = ControladorBoveda(RepositorioMemoria());
    await c.inicializar();
    addTearDown(c.dispose);
    expect(c.tamanoTexto, 100);
    expect(c.anchoTexto, 'normal');
    expect(c.medidaTexto, 720);
    expect(c.editorProporcional, isFalse);

    c.cambiarTamanoTexto(1);
    expect(c.tamanoTexto, 110);
    c.cambiarTamanoTexto(1);
    expect(c.tamanoTexto, 125);
    // Con la letra un cuarto mayor, caben las mismas letras en la línea.
    expect(c.medidaTexto, 900);
    c.cambiarTamanoTexto(20);
    expect(c.tamanoTexto, 160);
    c.cambiarTamanoTexto(-20);
    expect(c.tamanoTexto, 80);
    expect(c.medidaTexto, 576);

    c.configurar('texto_ancho', 'completo');
    expect(c.medidaTexto, double.infinity);

    // Un valor ajeno a los previstos no descoloca la nota.
    c
      ..configurar('texto_tamano', 137)
      ..configurar('texto_ancho', 'enorme')
      ..configurar('texto_editor', 'gótica');
    expect(c.tamanoTexto, 100);
    expect(c.anchoTexto, 'normal');
    expect(c.editorProporcional, isFalse);
    c.cambiarTamanoTexto(-1);
    expect(c.tamanoTexto, 90);
  });

  testWidgets('Al leer, crece el texto de la nota y no el resto', (p) async {
    final c = await preparar(p);
    expect(escala(p, lectura), 100);
    final alto = p.getSize(segundo.last).height;
    final altoPestana = p.getSize(find.text('Larga').first).height;

    c.configurar('texto_tamano', 140);
    await p.pumpAndSettle();
    expect(
      escala(p, find.descendant(of: lectura, matching: segundo).last),
      140,
    );
    expect(p.getSize(segundo.last).height, closeTo(alto * 1.4, .5));
    expect(escala(p, find.byType(PestanasNotas)), 100);
    expect(p.getSize(find.text('Larga').first).height, altoPestana);

    c.configurar('texto_tamano', 80);
    await p.pumpAndSettle();
    expect(p.getSize(segundo.last).height, closeTo(alto * .8, .5));
    expect(p.takeException(), isNull);
  });

  testWidgets('El tamaño se suma al que ya pide el sistema', (p) async {
    p.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(p.platformDispatcher.clearTextScaleFactorTestValue);
    final c = await preparar(p, preferencias: {'texto_tamano': 125});
    expect(c.tamanoTexto, 125);
    expect(escala(p, find.byType(PestanasNotas)), 150);
    expect(
      escala(p, find.descendant(of: lectura, matching: segundo).last),
      187.5,
    );
    expect(p.takeException(), isNull);
  });

  testWidgets('La línea se estrecha, se ensancha y crece con la letra', (
    p,
  ) async {
    final c = await preparar(p);
    expect(lineaLectura(p), 720);
    c.configurar('texto_ancho', 'estrecho');
    await p.pumpAndSettle();
    expect(lineaLectura(p), 580);
    c.configurar('texto_ancho', 'ancho');
    await p.pumpAndSettle();
    expect(lineaLectura(p), 920);

    c
      ..configurar('texto_ancho', 'normal')
      ..configurar('texto_tamano', 125);
    await p.pumpAndSettle();
    expect(lineaLectura(p), 900);

    // Sin límite, la línea llega a los márgenes de la nota.
    c
      ..configurar('texto_tamano', 100)
      ..configurar('texto_ancho', 'completo');
    await p.pumpAndSettle();
    expect(lineaLectura(p), p.getSize(lectura).width - 96);
    expect(lineaLectura(p), greaterThan(1200));
    expect(p.takeException(), isNull);
  });

  testWidgets('Al escribir valen el mismo tamaño y el mismo ancho', (p) async {
    final c = await preparar(p, modo: ModoEditor.editar);
    expect(p.getSize(columnaEdicion).width, 720);
    expect(escala(p, editor), 100);
    final renglon = p.getSize(editor).height;

    c
      ..configurar('texto_tamano', 125)
      ..configurar('texto_ancho', 'estrecho');
    await p.pumpAndSettle();
    expect(escala(p, editor), 125);
    expect(p.getSize(columnaEdicion).width, 725);
    // Mismas letras por renglón y letra mayor: el campo es más alto.
    expect(p.getSize(editor).height, greaterThan(renglon * 1.2));

    // Lo escrito sigue en su sitio al cambiar el tamaño.
    await p.enterText(editor, 'Texto nuevo');
    c.cambiarTamanoTexto(1);
    await p.pumpAndSettle();
    expect(p.widget<TextField>(editor).controller!.text, 'Texto nuevo');
    expect(c.notaPorId('larga')!.contenido, 'Texto nuevo');
    expect(p.takeException(), isNull);
  });

  testWidgets('Los números de línea crecen con el texto', (p) async {
    final c = await preparar(
      p,
      modo: ModoEditor.editar,
      preferencias: {'numeros_linea': true},
    );
    final numeros = find.byKey(const Key('numeros-linea'));
    final ancho = p.getSize(numeros).width;
    double hueco() => p.getTopLeft(editor).dx - p.getTopLeft(numeros).dx;
    expect(hueco(), closeTo(ancho, .01));

    c.configurar('texto_tamano', 160);
    await p.pumpAndSettle();
    expect(p.getSize(numeros).width, greaterThan(ancho + 6));
    // El campo se aparta lo que ocupan los números, sin pisarlos.
    expect(hueco(), closeTo(p.getSize(numeros).width, .01));
    expect(p.takeException(), isNull);
  });

  testWidgets('Para escribir se elige letra de ancho fijo o proporcional', (
    p,
  ) async {
    final c = await preparar(p, modo: ModoEditor.editar);
    TextStyle estilo() => p.widget<TextField>(editor).style!;
    expect(estilo().fontFamily, 'JetBrainsMono');
    c.configurar('texto_editor', 'proporcional');
    await p.pumpAndSettle();
    expect(estilo().fontFamily, 'Inter');
    expect(estilo().fontSize, 15);
    c.configurar('texto_editor', 'fijo');
    await p.pumpAndSettle();
    expect(estilo().fontFamily, 'JetBrainsMono');
    expect(p.takeException(), isNull);
  });

  testWidgets('Opciones → Apariencia ajusta tamaño, ancho y letra', (p) async {
    final c = await preparar(p, ventana: const Size(1280, 900));
    await p.tap(find.byTooltip('Opciones'));
    await p.pumpAndSettle();
    await p.tap(find.byKey(const ValueKey('opciones-apariencia')));
    await p.pumpAndSettle();
    expect(find.text('Texto de las notas'), findsOneWidget);

    final control = find.byKey(const Key('texto-tamano'));
    final valor = find.byKey(const Key('texto-tamano-valor'));
    final muestra = find.byKey(const Key('texto-muestra'));
    await p.ensureVisible(control);
    await p.pumpAndSettle();
    expect(p.widget<Text>(valor).data, '100 %');
    final altoMuestra = p.getSize(muestra).height;

    // El control tiene un tope por cada tamaño: al final está el mayor.
    final caja = p.getRect(control);
    await p.tapAt(Offset(caja.right - 8, caja.center.dy));
    await p.pumpAndSettle();
    expect(c.tamanoTexto, 160);
    expect(p.widget<Text>(valor).data, '160 %');
    expect(p.getSize(muestra).height, greaterThan(altoMuestra * 1.3));
    await p.tapAt(Offset(caja.left + 8, caja.center.dy));
    await p.pumpAndSettle();
    expect(c.tamanoTexto, 80);

    final ancho = find.byKey(const ValueKey('texto-ancho-ancho'));
    await p.ensureVisible(ancho);
    await p.pumpAndSettle();
    await p.tap(ancho);
    await p.pumpAndSettle();
    expect(c.anchoTexto, 'ancho');
    await p.tap(find.byKey(const ValueKey('texto-ancho-completo')));
    await p.pumpAndSettle();
    expect(c.anchoTexto, 'completo');

    final proporcional = find.byKey(
      const ValueKey('texto-editor-proporcional'),
    );
    await p.ensureVisible(proporcional);
    await p.pumpAndSettle();
    await p.tap(proporcional);
    await p.pumpAndSettle();
    expect(c.editorProporcional, isTrue);
    await p.tap(find.byKey(const ValueKey('texto-editor-fijo')));
    await p.pumpAndSettle();
    expect(c.editorProporcional, isFalse);

    // Se guarda con la bóveda, como el resto de las preferencias.
    expect(c.preferencias['texto_tamano'], 80);
    expect(c.preferencias['texto_ancho'], 'completo');
    expect(p.takeException(), isNull);
  });

  testWidgets('El apartado se lee en los cinco idiomas y en un móvil', (
    p,
  ) async {
    for (final idioma in GestorIdiomas.disponibles.keys) {
      await preparar(p, ventana: const Size(320, 640), idioma: idioma);
      await p.tap(find.byTooltip(t('Módulos')));
      await p.pumpAndSettle();
      await p.tap(find.text(t('Opciones')));
      await p.pumpAndSettle();
      await p.tap(find.byKey(const Key('seccion-opciones')));
      await p.pumpAndSettle();
      await p.tap(find.text(t('Apariencia')).last);
      await p.pumpAndSettle();
      await p.ensureVisible(
        find.byKey(const ValueKey('texto-editor-proporcional')),
      );
      await p.pumpAndSettle();
      expect(find.text(t('Texto de las notas')), findsOneWidget);
      expect(find.text(t('Ancho fijo')), findsOneWidget);
      expect(p.takeException(), isNull, reason: idioma);
      await p.pumpWidget(const SizedBox());
    }
  });

  testWidgets('La paleta agranda, reduce y restablece el texto', (p) async {
    final c = await preparar(p, ventana: const Size(1280, 800));
    Future<void> comando(String texto) async {
      await p.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await p.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await p.sendKeyEvent(LogicalKeyboardKey.keyP);
      await p.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await p.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await p.pumpAndSettle();
      await p.enterText(find.byKey(const Key('apertura-rapida')), '>$texto');
      await p.pumpAndSettle();
      expect(find.text(texto), findsOneWidget);
      await p.testTextInput.receiveAction(TextInputAction.done);
      await p.pumpAndSettle();
      expect(find.byType(AperturaRapida), findsNothing);
    }

    await comando('Texto más grande');
    expect(c.tamanoTexto, 110);
    await comando('Texto más grande');
    expect(c.tamanoTexto, 125);
    await comando('Texto más pequeño');
    expect(c.tamanoTexto, 110);
    await comando('Tamaño de texto normal');
    expect(c.tamanoTexto, 100);
    expect(p.takeException(), isNull);
  });

  testWidgets('Con la letra al máximo, un móvil estrecho no se desborda', (
    p,
  ) async {
    final c = await preparar(
      p,
      ventana: const Size(320, 640),
      preferencias: {'texto_tamano': 160, 'numeros_linea': true},
    );
    expect(lineaLectura(p), lessThanOrEqualTo(320 - 48));
    c.cambiarModoEditor(ModoEditor.editar);
    await p.pumpAndSettle();
    expect(p.getSize(columnaEdicion).width, lessThanOrEqualTo(320 - 48));
    c.configurar('texto_editor', 'proporcional');
    await p.pumpAndSettle();
    expect(p.takeException(), isNull);
  });
}
