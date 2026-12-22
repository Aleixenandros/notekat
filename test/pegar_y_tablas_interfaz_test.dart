// ignore_for_file: deprecated_member_use
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/aplicacion_notekat.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';
import 'package:notekat/interfaz/edicion/portapapeles_html.dart';

import 'soporte/repositorio_memoria.dart';

const tabla = '| A | B |\n| --- | --- |\n| 1 | 2 |\n| 3 | 4 |';

void main() {
  setUpAll(() async {
    await GestorIdiomas.instancia.cargar();
    GestorIdiomas.instancia.actual = 'es';
  });

  final campo = find.byKey(const Key('markdown-editor'));

  /// Abre una nota con [contenido] para editarla y deja el cursor en el
  /// principio de [cursor].
  Future<(ControladorBoveda, TextEditingController)> abrir(
    WidgetTester probador,
    String contenido, {
    String? cursor,
    Size tamano = const Size(1400, 900),
  }) async {
    probador.view.devicePixelRatio = 1;
    probador.view.physicalSize = tamano;
    addTearDown(probador.view.reset);
    final c = ControladorBoveda(RepositorioMemoria());
    await c.inicializar();
    addTearDown(c.dispose);
    c.crearNota(titulo: 'Prueba', contenido: contenido);
    c.cambiarModoEditor(ModoEditor.editar);
    await probador.pumpWidget(AplicacionNotekat(controller: c));
    await probador.pumpAndSettle();
    await probador.tap(campo);
    await probador.pumpAndSettle();
    final texto = probador.widget<TextField>(campo).controller!;
    texto.selection = TextSelection.collapsed(
      offset: cursor == null ? contenido.length : contenido.indexOf(cursor),
    );
    await probador.pumpAndSettle();
    return (c, texto);
  }

  void portapapeles(WidgetTester probador, String texto, [String? html]) {
    final anterior = lectorHtmlPortapapeles;
    lectorHtmlPortapapeles = () async => html;
    addTearDown(() => lectorHtmlPortapapeles = anterior);
    probador.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (llamada) async => switch (llamada.method) {
        'Clipboard.getData' => {'text': texto},
        'Clipboard.hasStrings' => {'value': true},
        _ => null,
      },
    );
    addTearDown(
      () => probador.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
  }

  Future<void> tecla(
    WidgetTester probador,
    LogicalKeyboardKey tecla, {
    bool control = false,
    bool mayus = false,
  }) async {
    if (control) await probador.sendKeyDownEvent(LogicalKeyboardKey.control);
    if (mayus) await probador.sendKeyDownEvent(LogicalKeyboardKey.shift);
    await probador.sendKeyEvent(tecla);
    if (mayus) await probador.sendKeyUpEvent(LogicalKeyboardKey.shift);
    if (control) await probador.sendKeyUpEvent(LogicalKeyboardKey.control);
    await probador.pumpAndSettle();
  }

  group('Pegar', () {
    const html = '<p>Con <b>fuerza</b></p><ul><li>uno</li><li>dos</li></ul>';
    const plano = 'Con fuerza\nuno\ndos';
    const convertido = 'Con **fuerza**\n\n- uno\n- dos';

    testWidgets('Ctrl+V conserva el formato y se deshace de una vez', (
      probador,
    ) async {
      final (c, texto) = await abrir(probador, 'Antes');
      portapapeles(probador, plano, html);
      await tecla(probador, LogicalKeyboardKey.keyV, control: true);
      expect(texto.text, 'Antes\n\n$convertido');
      expect(texto.selection.baseOffset, texto.text.length);
      expect(c.notaSeleccionada!.contenido, texto.text);
      await tecla(probador, LogicalKeyboardKey.keyZ, control: true);
      expect(texto.text, 'Antes');
    });

    testWidgets('Ctrl+Mayús+V pega el texto tal cual', (probador) async {
      final (_, texto) = await abrir(probador, 'Antes ');
      portapapeles(probador, plano, html);
      await tecla(
        probador,
        LogicalKeyboardKey.keyV,
        control: true,
        mayus: true,
      );
      expect(texto.text, 'Antes $plano');
    });

    testWidgets('Sin formato, en el código o si falla, se pega el texto', (
      probador,
    ) async {
      final (_, texto) = await abrir(
        probador,
        '```\nx\n```\n\n`y`',
        cursor: 'x',
      );
      portapapeles(probador, 'hola', '<b>hola</b>');
      await tecla(probador, LogicalKeyboardKey.keyV, control: true);
      expect(texto.text, '```\nholax\n```\n\n`y`');
      texto.selection = TextSelection.collapsed(
        offset: texto.text.indexOf('y'),
      );
      await tecla(probador, LogicalKeyboardKey.keyV, control: true);
      expect(texto.text, '```\nholax\n```\n\n`holay`');
      texto.selection = TextSelection.collapsed(offset: texto.text.length);
      portapapeles(probador, ' fin', '<span> fin</span>');
      await tecla(probador, LogicalKeyboardKey.keyV, control: true);
      expect(texto.text, endsWith('`holay` fin'));
      lectorHtmlPortapapeles = () async => throw PlatformException(code: 'x');
      await tecla(probador, LogicalKeyboardKey.keyV, control: true);
      expect(texto.text, endsWith('`holay` fin fin'));
    });

    testWidgets('Una dirección sobre lo elegido sigue haciendo un enlace', (
      probador,
    ) async {
      final (_, texto) = await abrir(probador, 'Ver guía');
      texto.selection = const TextSelection(baseOffset: 4, extentOffset: 8);
      portapapeles(
        probador,
        'https://ejemplo.es/a',
        '<a href="https://ejemplo.es/a">Otro texto</a>',
      );
      await tecla(probador, LogicalKeyboardKey.keyV, control: true);
      expect(texto.text, 'Ver [guía](https://ejemplo.es/a)');
    });

    testWidgets('En una celda, lo pegado no rompe la tabla', (probador) async {
      final (_, texto) = await abrir(probador, tabla, cursor: '1 |');
      portapapeles(probador, 'a|b', '<b>a|b</b>');
      await tecla(probador, LogicalKeyboardKey.keyV, control: true);
      expect(texto.text, contains(r'| **a\|b**1 |'));
    });

    testWidgets('El menú ofrece pegar con formato y sin él', (probador) async {
      final (_, texto) = await abrir(probador, 'Antes ');
      portapapeles(probador, 'hola', '<b>hola</b>');
      Future<void> elegir(String entrada) async {
        await probador.tapAt(
          probador.getTopLeft(campo) + const Offset(60, 20),
          buttons: kSecondaryMouseButton,
          kind: PointerDeviceKind.mouse,
        );
        await probador.pumpAndSettle();
        texto.selection = TextSelection.collapsed(offset: texto.text.length);
        await probador.tap(find.text(entrada));
        await probador.pumpAndSettle();
      }

      await elegir('Pegar sin formato');
      expect(texto.text, 'Antes hola');
      expect(find.text('Pegar sin formato'), findsNothing);
      await elegir('Pegar');
      expect(texto.text, 'Antes hola**hola**');
      expect(probador.takeException(), isNull);
    });
  });

  group('Tablas', () {
    testWidgets('Tab recorre las celdas y añade una fila al final', (
      probador,
    ) async {
      final (c, texto) = await abrir(probador, tabla, cursor: '3 |');
      await tecla(probador, LogicalKeyboardKey.tab);
      expect(texto.selection.textInside(texto.text), '4');
      await tecla(probador, LogicalKeyboardKey.tab, mayus: true);
      expect(texto.selection.textInside(texto.text), '3');
      await tecla(probador, LogicalKeyboardKey.tab);
      await tecla(probador, LogicalKeyboardKey.tab);
      expect(texto.text.split('\n'), hasLength(5));
      expect(c.notaSeleccionada!.contenido, texto.text);
    });

    testWidgets('El botón cambia la tabla del cursor, o inserta una', (
      probador,
    ) async {
      final (_, texto) = await abrir(probador, tabla, cursor: '1 |');
      Future<void> elegir(String accion) async {
        await probador.tap(find.byKey(const Key('menu-tabla')));
        await probador.pumpAndSettle();
        final entrada = find.byKey(ValueKey('tabla-$accion'));
        await probador.ensureVisible(entrada);
        await probador.pumpAndSettle();
        await probador.tap(entrada);
        await probador.pumpAndSettle();
      }

      await elegir('ordenarDescendente');
      List<List<String>> celdas() => [
        for (final linea in texto.text.split('\n'))
          [
            for (final celda in linea.substring(1, linea.length - 1).split('|'))
              celda.trim(),
          ],
      ];
      expect(celdas().skip(2), [
        ['3', '4'],
        ['1', '2'],
      ]);
      await elegir('eliminarColumna');
      expect(celdas().every((fila) => fila.length == 1), isTrue);
      await tecla(probador, LogicalKeyboardKey.keyZ, control: true);
      expect(celdas().every((fila) => fila.length == 2), isTrue);
      expect(probador.takeException(), isNull);
    });

    testWidgets('En el teléfono, el botón solo sale dentro de una tabla', (
      probador,
    ) async {
      final (_, texto) = await abrir(
        probador,
        'Texto\n\n$tabla',
        cursor: 'Texto',
        tamano: const Size(390, 844),
      );
      expect(find.byKey(const Key('menu-tabla')), findsNothing);
      texto.selection = TextSelection.collapsed(
        offset: texto.text.indexOf('1 |'),
      );
      await probador.pumpAndSettle();
      expect(find.byKey(const Key('menu-tabla')), findsOneWidget);
      await probador.tap(find.byKey(const Key('menu-tabla')));
      await probador.pumpAndSettle();
      await probador.tap(find.byKey(const ValueKey('tabla-filaDebajo')));
      await probador.pumpAndSettle();
      expect(texto.text.split('\n'), hasLength(7));
      expect(probador.takeException(), isNull);
    });
  });
}
