// ignore_for_file: deprecated_member_use
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/aplicacion_notekat.dart';
import 'package:notekat/dominio/nota.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';
import 'package:notekat/interfaz/componentes/apertura_rapida.dart';
import 'package:notekat/interfaz/componentes/dialogos_insercion.dart';
import 'package:notekat/interfaz/componentes/lectura_markdown.dart';
import 'package:notekat/interfaz/edicion/operaciones_markdown.dart';
import 'package:notekat/plugins/plugin_exportacion.dart';

import 'soporte/repositorio_memoria.dart';

/// El cursor o la selección se marcan con «|».
TextEditingValue v(String texto) {
  final inicio = texto.indexOf('|');
  final fin = texto.lastIndexOf('|');
  return TextEditingValue(
    text: texto.replaceAll('|', ''),
    selection: TextSelection(
      baseOffset: inicio,
      extentOffset: fin == inicio ? inicio : fin - 1,
    ),
  );
}

String m(TextEditingValue valor) {
  final s = valor.selection;
  final t = valor.text;
  return s.isCollapsed
      ? t.replaceRange(s.start, s.start, '|')
      : '${t.substring(0, s.start)}|${s.textInside(t)}|${t.substring(s.end)}';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await GestorIdiomas.instancia.cargar();
    if (Platform.environment['NOTEKAT_CAPTURAS'] == null) return;
    final iconos = File('${Platform.environment['NOTEKAT_ICONOS']}');
    for (final (familia, archivo) in [
      ('Inter', File('recursos/fuentes/Inter.ttf')),
      ('JetBrainsMono', File('recursos/fuentes/JetBrainsMono.ttf')),
      ('MaterialIcons', iconos),
    ]) {
      final datos = archivo.readAsBytesSync();
      await (FontLoader(
        familia,
      )..addFont(Future.value(ByteData.sublistView(datos)))).load();
    }
  });

  String titulo(String texto, int nivel) => OperacionesMarkdown.formatearLineas(
    v(texto),
    FormatoLinea.encabezado,
    'Encabezado',
    nivel: nivel,
  ).text;

  test('Los seis títulos se ponen, se cambian y se quitan', () {
    for (var n = 1; n <= 6; n++) {
      expect(titulo('Ho|la', n), '${'#' * n} Hola');
      expect(titulo('${'#' * n} Ho|la', n), 'Hola');
      expect(OperacionesMarkdown.nivelEncabezado(v('${'#' * n} Ho|la\nx')), n);
    }
    expect(titulo('### Ho|la', 1), '# Hola');
    expect(titulo('- [ ] Ho|la', 2), '## Hola');
    expect(OperacionesMarkdown.nivelEncabezado(v('#no|')), 0);
    expect(
      m(OperacionesMarkdown.textoNormal(v('## Ho|la\n- otra'))),
      'Ho|la\n- otra',
    );
    expect(
      OperacionesMarkdown.textoNormal(v('|> # a\n1. b\n- [x] c|')).text,
      'a\nb\nc',
    );
  });

  test('Quitar formato limpia lo seleccionado y lo que lo rodea', () {
    String q(String t) => OperacionesMarkdown.quitarFormato(v(t)).text;
    expect(q('## **a** *b* ~~c~~ ==d== <u>e</u> `f` g|'), 'a b c d e f g');
    expect(q('x **==|uno|==** y **dos**'), 'x uno y **dos**');
    expect(q('nombre_de_archivo 2 * 3 * 4|'), 'nombre_de_archivo 2 * 3 * 4');
  });

  test('Sangría y tabulador', () {
    expect(m(OperacionesMarkdown.tabular(v('- a|b'))), '  - a|b');
    expect(m(OperacionesMarkdown.tabular(v('10. a|b'))), '    10. a|b');
    expect(m(OperacionesMarkdown.tabular(v('a|b'))), 'a  |b');
    expect(OperacionesMarkdown.tabular(v('|a\n\n- b|')).text, '  a\n\n  - b');
    expect(m(OperacionesMarkdown.quitarSangria(v('  - a|b'))), '- a|b');
    expect(OperacionesMarkdown.quitarSangria(v('\ta|')).text, 'a');
    expect(m(OperacionesMarkdown.quitarSangria(v('   |a'))), ' |a');
    expect(m(OperacionesMarkdown.quitarSangria(v('|  a'))), '|a');
  });

  test('Intro continúa listas y citas y las termina si están vacías', () {
    String? i(String t) {
      final valor = v(t);
      final r = OperacionesMarkdown.continuarLinea(
        valor.text,
        valor.selection.start,
      );
      return r == null ? null : m(r);
    }

    expect(i('- uno|'), '- uno\n- |');
    expect(i('  9. uno|\n'), '  9. uno\n  10. |\n');
    expect(i('- [x] ho|la'), '- [x] ho\n- [ ] |la');
    expect(i('> cita|'), '> cita\n> |');
    expect(i('> - a|'), '> - a\n> - |');
    expect(i('a\n- |'), 'a\n|');
    expect(i('- [ ] |\nb'), '|\nb');
    for (final nada in ['hola|', '|- a', '- - -|', '```\n- a|', '2024 a|']) {
      expect(i(nada), isNull, reason: nada);
    }
    expect(i('```\nx\n```\n- a|'), '```\nx\n```\n- a\n- |');
    const f = ContinuadorListas();
    expect(m(f.formatEditUpdate(v('- a|'), v('- a\n|'))), '- a\n- |');
    // Pegar varias líneas no se toca.
    expect(m(f.formatEditUpdate(v('- a|'), v('- a\nb|'))), '- a\nb|');
  });

  test('Mover y duplicar líneas', () {
    String? mover(String t, bool arriba) {
      final r = OperacionesMarkdown.moverLineas(v(t), arriba: arriba);
      return r == null ? null : m(r);
    }

    expect(mover('a\nb|\nc', true), 'b|\na\nc');
    expect(mover('a\nb|\nc', false), 'a\nc\nb|');
    expect(mover('\nb|', true), 'b|\n');
    expect(mover('a|\n', false), '\na|');
    expect(mover('a|\nb', true), isNull);
    expect(mover('a\nb|', false), isNull);
    expect(m(OperacionesMarkdown.duplicarLineas(v('a|b\nc'))), 'ab\na|b\nc');
  });

  test('Bloques: código, tabla, separador y enlace', () {
    expect(
      m(OperacionesMarkdown.bloqueCodigo(v('|a\nb|'), 'código')),
      '```\n|a\nb|\n```',
    );
    expect(OperacionesMarkdown.bloqueCodigo(v('|```\na\n```|'), 'x').text, 'a');
    expect(
      OperacionesMarkdown.bloqueCodigo(v('|a ``` b|'), 'x').text,
      '````\na ``` b\n````',
    );
    expect(
      m(OperacionesMarkdown.insertarBloque(v('a|b'), '---')),
      'a\n\n---\n\n|b',
    );
    expect(m(OperacionesMarkdown.insertarBloque(v('|'), '---')), '---\n\n|');
    expect(
      OperacionesMarkdown.tabla(2, 1, 'Col'),
      '| Col 1 | Col 2 |\n| --- | --- |\n|     |     |',
    );
    expect(
      OperacionesMarkdown.enlace('a]b', 'https://x.es/a (1)'),
      r'[a\]b](https://x.es/a%20%281%29)',
    );
    expect(DialogoEnlace.normalizar('ejemplo.es'), 'https://ejemplo.es');
    expect(DialogoEnlace.normalizar('a@b.es'), 'mailto:a@b.es');
    expect(
      DialogoEnlace.normalizar('servidor:8080/x'),
      'https://servidor:8080/x',
    );
    expect(DialogoEnlace.normalizar('http://10.0.0.1'), 'http://10.0.0.1');
    for (final mala in ['', 'javascript:alert(1)', 'file:///etc', 'a b']) {
      expect(DialogoEnlace.normalizar(mala), isNull, reason: mala);
    }
  });

  test('El subrayado y el resaltado se exportan', () async {
    final archivo = await const PluginExportacion().exportar([
      Nota(
        id: 'a',
        titulo: 'A',
        contenido:
            '==re **n**== <u>su</u> `==no==` a == b <u onclick="x">z</u>',
        creadaEl: DateTime(2026),
        modificadaEl: DateTime(2026),
      ),
    ], FormatoExportacion.html);
    final html = utf8.decode(archivo.bytes);
    expect(html, contains('<mark>re <strong>n</strong></mark> <u>su</u>'));
    expect(html, contains('<code>==no==</code> a == b'));
    expect(html, isNot(contains('<u onclick')));
  });

  Future<(ControladorBoveda, TextEditingController)> preparar(
    WidgetTester p,
    String contenido, {
    Size tamano = const Size(1440, 900),
  }) async {
    p.view.devicePixelRatio = 1;
    p.view.physicalSize = tamano;
    addTearDown(p.view.reset);
    GestorIdiomas.instancia.actual = 'es';
    final c = ControladorBoveda(RepositorioMemoria());
    addTearDown(c.dispose);
    await c.inicializar();
    c.crearNota(titulo: 'Prueba', contenido: contenido);
    await p.pumpWidget(
      RepaintBoundary(child: AplicacionNotekat(controller: c)),
    );
    await p.pumpAndSettle();
    final campo = find.byKey(const Key('markdown-editor'));
    return (c, p.widget<TextField>(campo).controller!);
  }

  Future<void> captura(WidgetTester p, String nombre) async {
    final salida = Platform.environment['NOTEKAT_CAPTURAS'];
    if (salida == null) return;
    final borde = p.renderObject<RenderRepaintBoundary>(
      find.byType(RepaintBoundary).first,
    );
    await p.runAsync(() async {
      final imagen = await borde.toImage();
      final datos = await imagen.toByteData(format: ui.ImageByteFormat.png);
      File('$salida/$nombre.png').writeAsBytesSync(datos!.buffer.asUint8List());
    });
  }

  testWidgets('La barra pone títulos, subrayado, tablas y enlaces', (p) async {
    final (c, texto) = await preparar(p, 'Hola');
    texto.selection = const TextSelection.collapsed(offset: 2);
    await p.pump();
    for (final (nivel, esperado) in [(1, '# Hola'), (6, '###### Hola')]) {
      await p.tap(find.byKey(const Key('menu-encabezados')));
      await p.pumpAndSettle();
      await captura(p, 'titulos');
      await p.tap(find.byKey(ValueKey('encabezado-$nivel')));
      await p.pumpAndSettle();
      expect(texto.text, esperado);
      expect(find.text('T$nivel'), findsOneWidget);
    }
    await p.tap(find.byKey(const Key('menu-encabezados')));
    await p.pumpAndSettle();
    await p.tap(find.byKey(const ValueKey('encabezado-0')));
    await p.pumpAndSettle();
    expect(texto.text, 'Hola');

    texto.selection = const TextSelection(baseOffset: 0, extentOffset: 4);
    await p.tap(find.byTooltip('Subrayado (Ctrl/Cmd+U)'));
    await p.pumpAndSettle();
    expect(texto.text, '<u>Hola</u>');
    await p.tap(find.byTooltip('Quitar formato'));
    await p.pumpAndSettle();
    expect(texto.text, 'Hola');

    texto.selection = const TextSelection.collapsed(offset: 4);
    await p.tap(find.byKey(const Key('menu-insertar')));
    await p.pumpAndSettle();
    await captura(p, 'insertar');
    await p.tap(find.byKey(const ValueKey('insertar-Tabla')));
    await p.pumpAndSettle();
    await p.tap(find.byTooltip('Columnas −1'));
    await p.pumpAndSettle();
    await p.tap(find.text('Insertar'));
    await p.pumpAndSettle();
    expect(texto.text, startsWith('Hola\n\n| Columna 1 | Columna 2 |\n'));
    expect(texto.selection.textInside(texto.text), 'Columna 1');

    texto.value = v('ver |esto|');
    await p.tap(find.byTooltip('Enlace web (Ctrl/Cmd+K)'));
    await p.pumpAndSettle();
    await p.enterText(find.byKey(const Key('enlace-direccion')), 'x y');
    await p.tap(find.text('Insertar'));
    await p.pumpAndSettle();
    expect(find.text('Escribe una dirección válida.'), findsOneWidget);
    await p.enterText(find.byKey(const Key('enlace-direccion')), 'x.es');
    await p.tap(find.text('Insertar'));
    await p.pumpAndSettle();
    expect(texto.text, 'ver [esto](https://x.es)');

    // Sin selección, se elige la nota de una lista.
    texto.value = v('|');
    await p.tap(find.byTooltip('Enlazar una nota'));
    await p.pumpAndSettle();
    expect(find.byType(AperturaRapida), findsOneWidget);
    await p.testTextInput.receiveAction(TextInputAction.done);
    await p.pumpAndSettle();
    expect(texto.text, matches(RegExp(r'^\[\[.+\]\]$')));
    expect(
      c.notaPorTitulo(texto.text.replaceAll(RegExp(r'[\[\]]'), '')),
      isNotNull,
    );
    expect(p.takeException(), isNull);
  });

  testWidgets('Los atajos actúan en el editor', (p) async {
    final (_, texto) = await preparar(p, '- uno');
    await p.tap(find.byKey(const Key('markdown-editor')));
    await p.pumpAndSettle();
    Future<void> pulsar(
      LogicalKeyboardKey tecla, {
      List<LogicalKeyboardKey> con = const [],
    }) async {
      for (final t in con) {
        await p.sendKeyDownEvent(t);
      }
      await p.sendKeyEvent(tecla);
      for (final t in con.reversed) {
        await p.sendKeyUpEvent(t);
      }
      await p.pumpAndSettle();
    }

    const control = LogicalKeyboardKey.controlLeft;
    const mayus = LogicalKeyboardKey.shiftLeft;
    texto.value = v('- uno|');
    await pulsar(LogicalKeyboardKey.tab);
    expect(texto.text, '  - uno');
    await pulsar(LogicalKeyboardKey.tab, con: [mayus]);
    expect(texto.text, '- uno');
    p.testTextInput.updateEditingValue(v('- uno\n|'));
    await p.pumpAndSettle();
    expect(texto.text, '- uno\n- ');
    texto.value = v('uno|\ndos');
    await pulsar(LogicalKeyboardKey.digit3, con: [control]);
    expect(texto.text, '### uno\ndos');
    await pulsar(LogicalKeyboardKey.digit0, con: [control]);
    expect(texto.text, 'uno\ndos');
    await pulsar(
      LogicalKeyboardKey.arrowDown,
      con: [LogicalKeyboardKey.altLeft],
    );
    expect(texto.text, 'dos\nuno');
    texto.value = v('|uno|');
    await pulsar(LogicalKeyboardKey.keyU, con: [control]);
    expect(texto.text, '<u>uno</u>');

    // Código: en la línea con comillas, y con varias líneas, un bloque, que
    // es lo que conserva los saltos al leer.
    texto.value = v('a |uno| b');
    await pulsar(LogicalKeyboardKey.keyE, con: [control]);
    expect(texto.text, 'a `uno` b');
    texto.value = v('antes\n|<table>\n<tr>|\n</table>\nfin');
    await pulsar(LogicalKeyboardKey.keyE, con: [control]);
    expect(texto.text, 'antes\n```\n<table>\n<tr>\n```\n</table>\nfin');
    // Con el bloque entero seleccionado, lo quita.
    texto.value = v('antes\n|```\n<table>\n<tr>\n```|\nfin');
    await pulsar(LogicalKeyboardKey.keyE, con: [control]);
    expect(texto.text, 'antes\n<table>\n<tr>\nfin');
    // El botón de la barra hace lo mismo.
    texto.value = v('|uno\ndos|');
    await p.tap(find.byTooltip('Código (Ctrl/Cmd+E)'));
    await p.pumpAndSettle();
    expect(texto.text, '```\nuno\ndos\n```');
    expect(p.takeException(), isNull);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  testWidgets('La lectura muestra seis títulos, resaltado y subrayado', (
    p,
  ) async {
    final (c, _) = await preparar(
      p,
      '${[for (var i = 1; i <= 6; i++) '${'#' * i} Nivel $i'].join('\n\n')}\n\nuno ==dos **y medio**== <u>tres</u> cuatro',
    );
    await captura(p, 'editor');
    c.cambiarModoEditor(ModoEditor.dividir);
    await p.pumpAndSettle();
    await captura(p, 'dividir');
    c.cambiarModoEditor(ModoEditor.leer);
    await p.pumpAndSettle();
    final estilos = <String, TextStyle?>{};
    final lectura = find.byType(CuerpoLectura);
    for (final w in p.widgetList<RichText>(
      find.descendant(of: lectura, matching: find.byType(RichText)),
    )) {
      w.text.visitChildren((s) {
        if (s is TextSpan && s.text != null) estilos[s.text!] = s.style;
        return true;
      });
    }
    expect(estilos['dos ']!.backgroundColor, isNotNull);
    expect(estilos['y medio']!.backgroundColor, isNotNull);
    expect(estilos['y medio']!.fontWeight, FontWeight.w600);
    // Todo el párrafo se selecciona junto.
    expect(find.text('uno dos y medio tres cuatro'), findsOneWidget);
    expect(estilos['tres']!.decoration, TextDecoration.underline);
    final tamanos = [
      for (var i = 1; i <= 6; i++) estilos['Nivel $i']!.fontSize!,
    ];
    for (var i = 1; i < 6; i++) {
      expect(tamanos[i], lessThan(tamanos[i - 1]));
    }
    expect(p.takeException(), isNull);
  });

  testWidgets('En el móvil la barra cabe en una línea', (p) async {
    final (c, texto) = await preparar(p, 'Hola', tamano: const Size(360, 640));
    final barra = find.byKey(const Key('barra-formato'));
    expect(p.getSize(barra).height, 43);
    // No se desplaza: lo que no cabe está en «Más».
    expect(
      find.descendant(of: barra, matching: find.byType(Scrollable)),
      findsNothing,
    );
    final mas = find.byKey(const Key('formato-mas'));
    expect(mas, findsOneWidget);
    expect(p.getTopRight(mas).dx, lessThanOrEqualTo(360));
    for (final visible in ['Lista', 'Enlace web', 'Negrita']) {
      expect(find.byKey(ValueKey('formato-$visible')), findsOneWidget);
    }
    expect(find.byKey(const Key('menu-encabezados')), findsOneWidget);
    expect(find.byKey(const ValueKey('formato-Cita')), findsNothing);
    await captura(p, 'movil');

    texto.selection = const TextSelection.collapsed(offset: 2);
    await p.tap(mas);
    await p.pumpAndSettle();
    await captura(p, 'movil-mas');
    // Ofrece lo que falta, también lo del menú Insertar, y nada repetido.
    expect(find.byKey(const ValueKey('mas-Negrita')), findsNothing);
    expect(find.byKey(const ValueKey('insertar-Tabla')), findsOneWidget);
    await p.tap(find.byKey(const ValueKey('mas-Cita')));
    await p.pumpAndSettle();
    expect(c.notaSeleccionada!.contenido, '> Hola');

    await p.tap(mas);
    await p.pumpAndSettle();
    await p.ensureVisible(find.byKey(const ValueKey('mas-Números de línea')));
    await p.tap(find.byKey(const ValueKey('mas-Números de línea')));
    await p.pumpAndSettle();
    expect(c.numerosLinea, isTrue);
    expect(p.takeException(), isNull);
  });

  testWidgets(
    'Con más sitio caben más botones y sin sitio de sobra no hay «Más»',
    (p) async {
      await preparar(p, 'Hola', tamano: const Size(360, 640));
      int visibles() => find
          .descendant(
            of: find.byKey(const Key('barra-formato')),
            matching: find.byType(IconButton),
          )
          .evaluate()
          .length;
      final enMovil = visibles();
      p.view.physicalSize = const Size(560, 800);
      await p.pumpAndSettle();
      expect(visibles(), greaterThan(enMovil));
      expect(find.byKey(const Key('formato-mas')), findsOneWidget);
      p.view.physicalSize = const Size(1440, 900);
      await p.pumpAndSettle();
      expect(find.byKey(const Key('formato-mas')), findsNothing);
      expect(find.byKey(const ValueKey('formato-Cita')), findsOneWidget);
      expect(p.takeException(), isNull);
    },
  );

  // DIS-03: escribir en un teléfono de 360 × 640 con el teclado en pantalla.
  group('Con el teclado del teléfono', () {
    const alto = 640.0;
    const teclado = 280.0;
    final soloTelefono = TargetPlatformVariant.only(TargetPlatform.android);
    final barra = find.byKey(const Key('barra-formato'));
    final campo = find.byKey(const Key('markdown-editor'));
    // En el teléfono, la fila de herramientas de la nota es la cabecera.
    final cabecera = find.byKey(const Key('cabecera-espacio'));
    final navegacion = find.byKey(const Key('movil-nueva'));
    final lineas = [for (var i = 1; i <= 40; i++) 'Línea $i'].join('\n');

    Future<void> sacarTeclado(WidgetTester p) async {
      await p.showKeyboard(campo);
      p.view.viewInsets = const FakeViewPadding(bottom: teclado);
      await p.pumpAndSettle();
    }

    /// Dónde se dibuja el cursor, en coordenadas de la pantalla.
    Rect cursor(WidgetTester p) {
      final editable = p.state<EditableTextState>(
        find.descendant(of: campo, matching: find.byType(EditableText)),
      );
      final render = editable.renderEditable;
      return MatrixUtils.transformRect(
        render.getTransformTo(null),
        render.getLocalRectForCaret(editable.textEditingValue.selection.extent),
      );
    }

    /// El cursor entero cabe en lo que dejan libre las herramientas de la
    /// nota, por arriba, y la barra de formato pegada al teclado, por abajo.
    void cursorALaVista(WidgetTester p, String cuando) {
      final rect = cursor(p);
      expect(p.getRect(barra).bottom, alto - teclado, reason: cuando);
      expect(
        rect.top,
        greaterThanOrEqualTo(p.getRect(cabecera).bottom),
        reason: cuando,
      );
      expect(
        rect.bottom,
        lessThanOrEqualTo(p.getRect(barra).top),
        reason: cuando,
      );
    }

    /// Se sube a releer el principio: el cursor queda fuera de la vista.
    Future<void> subirAlPrincipio(WidgetTester p) async {
      Scrollable.of(p.element(campo)).position.jumpTo(0);
      await p.pumpAndSettle();
      expect(cursor(p).top, greaterThan(alto - teclado));
    }

    testWidgets('la barra de formato baja a tocarlo y lo secundario se '
        'aparta', (p) async {
      final (c, _) = await preparar(p, lineas, tamano: const Size(360, alto));
      // Sin teclado: la barra sobre el texto y, flotando, los botones.
      expect(p.getRect(barra).bottom, lessThanOrEqualTo(p.getRect(campo).top));
      expect(navegacion, findsOneWidget);
      final editable = find.descendant(
        of: campo,
        matching: find.byType(EditableText),
      );
      final antes = p.state<EditableTextState>(editable);

      await sacarTeclado(p);
      await captura(p, 'movil-teclado');
      // El campo es el mismo y conserva el teclado: mover la barra no lo
      // rehace.
      expect(p.state<EditableTextState>(editable), same(antes));
      expect(p.testTextInput.isVisible, isTrue);
      final rect = p.getRect(barra);
      expect(rect, const Rect.fromLTWH(0, alto - teclado - 43, 360, 43));
      // Deshacer, lista, enlace y «Más», enteros dentro de la fila.
      for (final boton in [
        find.byTooltip('Deshacer'),
        find.byKey(const ValueKey('formato-Lista')),
        find.byKey(const ValueKey('formato-Enlace web')),
        find.byKey(const Key('formato-mas')),
      ]) {
        expect(find.descendant(of: barra, matching: boton), findsOneWidget);
        expect(rect.expandToInclude(p.getRect(boton)), rect);
      }
      expect(navegacion, findsNothing);
      expect(find.textContaining('palabras'), findsNothing);
      // La salida sigue a mano y entera: nada se desplaza bajo la cabecera.
      expect(find.byKey(const Key('herramientas-nota')), findsNothing);
      expect(p.getRect(cabecera).top, 0);
      for (final salida in [
        find.byKey(const ValueKey('modo-leer')),
        find.byTooltip('Abrir bóveda'),
      ]) {
        expect(p.getRect(salida).top, greaterThanOrEqualTo(0));
        expect(p.getRect(salida).bottom, lessThanOrEqualTo(rect.top));
      }

      // Al guardar el teclado todo vuelve a su sitio.
      p.view.resetViewInsets();
      await p.pumpAndSettle();
      expect(p.getRect(barra).bottom, lessThanOrEqualTo(p.getRect(campo).top));
      expect(navegacion, findsOneWidget);

      // Y al pasar a leer, aunque el teclado siga un momento en pantalla.
      p.view.viewInsets = const FakeViewPadding(bottom: teclado);
      await p.pumpAndSettle();
      expect(navegacion, findsNothing);
      await p.tap(find.byKey(const ValueKey('modo-leer')));
      await p.pumpAndSettle();
      expect(c.modoEditor, ModoEditor.leer);
      expect(navegacion, findsOneWidget);
      expect(p.takeException(), isNull);
    }, variant: soloTelefono);

    testWidgets('se ve el cursor al crear una lista, insertar un enlace y '
        'deshacer', (p) async {
      final (_, texto) = await preparar(
        p,
        lineas,
        tamano: const Size(360, alto),
      );
      await sacarTeclado(p);
      // Se escribe al final: el propio campo lleva el cursor a la vista.
      p.testTextInput.updateEditingValue(
        TextEditingValue(
          text: '$lineas\nCompra',
          selection: TextSelection.collapsed(offset: lineas.length + 7),
        ),
      );
      await p.pumpAndSettle();
      cursorALaVista(p, 'al escribir');

      await subirAlPrincipio(p);
      await p.tap(find.byKey(const ValueKey('formato-Lista')));
      await p.pumpAndSettle();
      expect(texto.text, '$lineas\n- Compra');
      cursorALaVista(p, 'tras la lista');

      await subirAlPrincipio(p);
      await p.tap(find.byKey(const ValueKey('formato-Enlace web')));
      await p.pumpAndSettle();
      await p.enterText(find.byKey(const Key('enlace-direccion')), 'x.es');
      await p.tap(find.text('Insertar'));
      await p.pumpAndSettle();
      expect(texto.text, endsWith('](https://x.es)'));
      cursorALaVista(p, 'tras el enlace');

      await subirAlPrincipio(p);
      await p.tap(find.byTooltip('Deshacer'));
      await p.pumpAndSettle();
      expect(texto.text, '$lineas\n- Compra');
      cursorALaVista(p, 'tras deshacer');
      expect(p.takeException(), isNull);
    }, variant: soloTelefono);

    testWidgets('«Más» cambia el teclado por el panel y conserva la '
        'selección', (p) async {
      final (c, texto) = await preparar(
        p,
        lineas,
        tamano: const Size(360, alto),
      );
      await sacarTeclado(p);
      const seleccion = TextSelection(baseOffset: 0, extentOffset: 7);
      texto.selection = seleccion;
      await p.pump();
      final mas = find.byKey(const Key('formato-mas'));
      await p.tap(mas);
      await p.pump();
      // Pide que se esconda el teclado, que tarda un momento: la barra no
      // salta mientras baja.
      expect(p.testTextInput.isVisible, isFalse);
      expect(p.getRect(barra).bottom, alto - teclado);
      p.view.viewInsets = const FakeViewPadding(bottom: teclado / 2);
      await p.pump();
      expect(p.getRect(barra).bottom, alto - teclado);
      p.view.resetViewInsets();
      await p.pumpAndSettle();
      expect(p.getRect(barra).bottom, alto - teclado);
      final panel = find.byKey(const Key('panel-formato'));
      expect(
        p.getRect(panel),
        const Rect.fromLTWH(0, alto - teclado, 360, teclado),
      );
      expect(texto.selection, seleccion);
      // Se sigue escribiendo: los botones flotantes no asoman.
      expect(navegacion, findsNothing);
      await captura(p, 'movil-panel');

      // Varios formatos seguidos, sin volver a abrirlo.
      await p.tap(find.byKey(const ValueKey('mas-Tachado')));
      await p.pumpAndSettle();
      expect(texto.text, startsWith('~~Línea 1~~\nLínea 2'));
      expect(panel, findsOneWidget);
      await p.tap(find.byKey(const ValueKey('panel-nivel-2')));
      await p.pumpAndSettle();
      expect(texto.text, startsWith('## ~~Línea 1~~\nLínea 2'));
      final numeros = find.byKey(const ValueKey('mas-Números de línea'));
      await p.scrollUntilVisible(
        numeros,
        120,
        scrollable: find.descendant(
          of: panel,
          matching: find.byType(Scrollable),
        ),
      );
      await p.tap(numeros);
      await p.pumpAndSettle();
      expect(c.numerosLinea, isTrue);

      // El mismo botón devuelve el teclado, que al subir cierra el panel.
      await p.tap(mas);
      await p.pump();
      expect(p.testTextInput.isVisible, isTrue);
      p.view.viewInsets = const FakeViewPadding(bottom: teclado);
      await p.pumpAndSettle();
      expect(panel, findsNothing);
      expect(p.getRect(barra).bottom, alto - teclado);

      // El menú de títulos no se mete bajo el teclado.
      Rect menu(Finder entrada) => p.getRect(
        find
            .ancestor(of: entrada, matching: find.byType(SingleChildScrollView))
            .first,
      );
      await p.tap(find.byKey(const Key('menu-encabezados')));
      await p.pumpAndSettle();
      final normal = find.byKey(const ValueKey('encabezado-0'));
      expect(menu(normal).bottom, lessThanOrEqualTo(p.getRect(barra).top));
      await p.ensureVisible(normal);
      await p.pumpAndSettle();
      expect(p.getRect(normal).bottom, lessThanOrEqualTo(p.getRect(barra).top));
      expect(p.takeException(), isNull);
    }, variant: soloTelefono);

    testWidgets('Atrás y pasar a leer cierran el panel de formato', (p) async {
      final (c, _) = await preparar(p, lineas, tamano: const Size(360, alto));
      final panel = find.byKey(const Key('panel-formato'));
      Future<void> abrir() async {
        await sacarTeclado(p);
        await p.tap(find.byKey(const Key('formato-mas')));
        p.view.resetViewInsets();
        await p.pumpAndSettle();
        expect(panel, findsOneWidget);
      }

      await abrir();
      await p.binding.handlePopRoute();
      await p.pumpAndSettle();
      expect(panel, findsNothing);
      expect(navegacion, findsOneWidget);

      await abrir();
      await p.tap(find.byKey(const ValueKey('modo-leer')));
      await p.pumpAndSettle();
      expect(c.modoEditor, ModoEditor.leer);
      expect(panel, findsNothing);
      expect(navegacion, findsOneWidget);
      c.cambiarModoEditor(ModoEditor.editar);
      await p.pumpAndSettle();
      expect(panel, findsNothing);
      expect(p.takeException(), isNull);
    }, variant: soloTelefono);

    testWidgets('en una pantalla más ancha la barra no se mueve', (p) async {
      await preparar(p, lineas, tamano: const Size(800, alto));
      expect(navegacion, findsOneWidget);
      await sacarTeclado(p);
      expect(p.getRect(barra).bottom, lessThanOrEqualTo(p.getRect(campo).top));
      // Los botones flotan sobre el texto: al escribir, también se apartan.
      expect(navegacion, findsNothing);
      expect(p.takeException(), isNull);
    }, variant: soloTelefono);
  });
}
