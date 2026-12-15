// ignore_for_file: deprecated_member_use
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/aplicacion_notekat.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';
import 'package:notekat/interfaz/edicion/controlador_texto_nota.dart';
import 'package:notekat/interfaz/edicion/resaltado_markdown.dart';

import 'soporte/repositorio_memoria.dart';

List<String> ocultas(String texto) => [
  for (final m in ResaltadoMarkdown.analizarVivo(texto).marcas)
    texto.substring(m.inicio, m.fin),
];

List<(String, PiezaViva)> piezas(String texto) => [
  for (final p in ResaltadoMarkdown.analizarVivo(texto).piezas)
    (texto[p.posicion], p.pieza),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GestorIdiomas.instancia.cargar());

  test('Oculta solo las marcas y deja el contenido', () {
    expect(ocultas('**hola** y *adiós*'), ['**', '**', '*', '*']);
    expect(ocultas('## Título'), ['## ']);
    // Sin texto, el título conserva sus signos para no desaparecer.
    expect(ocultas('## '), isEmpty);
    expect(ocultas('~~a~~ ==b== <u>c</u> `d`'), [
      '`',
      '`',
      '==',
      '==',
      '<u>',
      '</u>',
      '~~',
      '~~',
    ]);
    expect(ocultas('[texto](https://a.es "t")'), ['[', '](https://a.es "t")']);
    expect(ocultas('[[Nota|alias]] ![[Otra]]'), [
      '[[Nota|',
      ']]',
      '[[',
      ']]',
      '!',
    ]);
    expect(ocultas(r'\*no\*'), [r'\', r'\']);
    // El análisis de siempre no cambia.
    expect(
      ResaltadoMarkdown.analizar('**hola**').single.parte,
      ParteMarkdown.negrita,
    );
  });

  test('Dibuja viñetas, casillas, citas, separadores e imágenes', () {
    expect(piezas('- uno\n* dos\n1. tres'), [
      ('-', PiezaViva.vineta),
      ('*', PiezaViva.vineta),
    ]);
    const casillas = '- [ ] por hacer\n  - [x] hecho';
    expect(piezas(casillas), [
      (' ', PiezaViva.casilla),
      ('x', PiezaViva.casilla),
    ]);
    expect(ocultas(casillas), ['- [', ']', '- [', ']']);
    expect(piezas('> > cita'), [('>', PiezaViva.cita), ('>', PiezaViva.cita)]);
    expect(piezas('---'), [('-', PiezaViva.separador)]);
    expect(ocultas('---'), ['--']);
    final imagen = ResaltadoMarkdown.analizarVivo('![Gato](adjunto:abc "t")');
    expect(imagen.piezas.single.destino, 'adjunto:abc');
    expect(imagen.piezas.single.alternativa, 'Gato');
    expect(imagen.marcas.single.inicio, 1);
  });

  test('El código y la cabecera YAML se quedan como están', () {
    expect(ocultas('```\n**no**\n- no\n```'), isEmpty);
    expect(piezas('```\n- no\n```'), isEmpty);
    const yaml = '---\ntitulo: x\n---\n**sí**';
    expect(piezas(yaml), isEmpty);
    expect(ocultas(yaml), ['**', '**']);
    expect(ResaltadoMarkdown.analizarVivo(yaml).bloques, hasLength(3));
  });

  testWidgets('Las marcas asoman solo en la línea del cursor', (p) async {
    late BuildContext contexto;
    await p.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (c) {
            contexto = c;
            return const SizedBox();
          },
        ),
      ),
    );
    const texto = '**uno**\n**dos**';
    final control = ControladorTextoNota(text: texto)..vistaViva = true;
    addTearDown(control.dispose);
    List<InlineSpan> hijos() => control
        .buildTextSpan(
          context: contexto,
          style: const TextStyle(fontSize: 15),
          withComposing: false,
        )
        .children!;
    double? tamano(int inicio) {
      var posicion = 0;
      for (final hijo in hijos().cast<TextSpan>()) {
        if (posicion == inicio) return hijo.style?.fontSize;
        posicion += hijo.text!.length;
      }
      return null;
    }

    bool oculta(int inicio) => (tamano(inicio) ?? 15) < 1;
    control.selection = const TextSelection.collapsed(offset: 10);
    expect(oculta(0), isTrue);
    expect(oculta(8), isFalse);
    control.selection = const TextSelection.collapsed(offset: 2);
    expect(oculta(0), isFalse);
    expect(oculta(8), isTrue);
    // El texto llega entero, aunque no se vea.
    expect(hijos().cast<TextSpan>().map((h) => h.text).join(), texto);
  });

  testWidgets('En la aplicación se escribe, se ve y se marca', (p) async {
    p.view.devicePixelRatio = 1;
    p.view.physicalSize = const Size(1280, 1000);
    addTearDown(p.view.reset);
    GestorIdiomas.instancia.actual = 'es';
    final c = ControladorBoveda(RepositorioMemoria());
    await c.inicializar();
    addTearDown(c.dispose);
    await p.pumpWidget(
      RepaintBoundary(child: AplicacionNotekat(controller: c)),
    );
    await p.pumpAndSettle();
    final salida = Platform.environment['NOTEKAT_CAPTURAS'];
    if (salida != null) {
      for (final (nombre, ruta) in [
        ('Inter', 'recursos/fuentes/Inter.ttf'),
        ('JetBrainsMono', 'recursos/fuentes/JetBrainsMono.ttf'),
        (
          'MaterialIcons',
          '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
        ),
      ]) {
        final bytes = File(ruta).readAsBytesSync();
        await (FontLoader(
          nombre,
        )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
      }
    }
    Future<void> captura(String nombre) async {
      await p.pumpAndSettle();
      if (salida == null) return;
      final borde = p.renderObject<RenderRepaintBoundary>(
        find.byType(RepaintBoundary).first,
      );
      await p.runAsync(() async {
        final imagen = await borde.toImage();
        final datos = await imagen.toByteData(format: ui.ImageByteFormat.png);
        File('$salida/$nombre.png')
            .writeAsBytesSync(datos!.buffer.asUint8List());
      });
    }

    c.crearNota(titulo: 'Viva');
    c.cambiarModoEditor(ModoEditor.editar);
    await p.pumpAndSettle();
    await p.tap(find.byKey(const Key('alternar-vista-viva')));
    await p.pumpAndSettle();
    expect(c.vistaViva, isTrue);
    final campo = find.byKey(const Key('markdown-editor'));
    const texto =
        '# Resumen\n\nEscribo **hola** y *adiós* con `código` y [un enlace](https://ejemplo.es).\n\n'
        '---\n\n## Tareas\n- [ ] Pendiente\n- [x] Hecha\n- Una viñeta\n\n'
        '> Una cita\n\n```\n**sin tocar**\n```\n';
    await p.enterText(campo, texto);
    final control =
        p.widget<TextField>(campo).controller! as ControladorTextoNota;
    expect(control.vistaViva, isTrue);
    // El cursor al final: ninguna línea con formato enseña sus marcas.
    control.selection = TextSelection.collapsed(offset: texto.length);
    await captura('vista_viva');
    final editable = p
        .state<EditableTextState>(
          find.descendant(of: campo, matching: find.byType(EditableText)),
        )
        .renderEditable;
    double ancho(int inicio, int fin) => editable
        .getBoxesForSelection(
          TextSelection(baseOffset: inicio, extentOffset: fin),
        )
        .fold(0.0, (suma, caja) => suma + caja.right - caja.left);
    final negrita = texto.indexOf('**hola**');
    expect(ancho(negrita, negrita + 2), lessThan(1));
    expect(ancho(negrita + 2, negrita + 6), greaterThan(10));

    // En su línea, la negrita enseña los asteriscos.
    control.selection = TextSelection.collapsed(offset: negrita + 4);
    await captura('vista_viva_cursor');
    c.configurar('texto_editor', 'proporcional');
    await captura('vista_viva_proporcional');
    expect(ancho(negrita, negrita + 2), greaterThan(3));

    // La casilla se marca al pulsarla, sin mover el cursor.
    final casilla = texto.indexOf('- [ ]') + 3;
    await p.tap(find.byKey(ValueKey('casilla-viva-$casilla')));
    await p.pumpAndSettle();
    expect(control.text[casilla], 'x');
    expect(c.notaSeleccionada!.contenido, contains('- [x] Pendiente'));
    expect(control.selection.baseOffset, negrita + 4);

    // Al dividir, la mitad del Markdown lo enseña tal cual.
    c.cambiarModoEditor(ModoEditor.dividir);
    await p.pumpAndSettle();
    final mitad =
        p.widget<TextField>(campo).controller! as ControladorTextoNota;
    expect(mitad.vistaViva, isFalse);
    expect(find.byKey(const Key('alternar-vista-viva')), findsNothing);
    c.cambiarModoEditor(ModoEditor.editar);
    await p.pumpAndSettle();
    expect(
      (p.widget<TextField>(campo).controller! as ControladorTextoNota)
          .vistaViva,
      isTrue,
    );

    // Se apaga desde Opciones.
    await p.tap(find.byTooltip('Opciones'));
    await p.pumpAndSettle();
    final opcion = find.byKey(const Key('vista-viva-opcion'));
    await p.ensureVisible(opcion);
    await p.pumpAndSettle();
    await p.tap(opcion);
    await p.pumpAndSettle();
    expect(c.vistaViva, isFalse);
    expect(p.takeException(), isNull);
  });
}
