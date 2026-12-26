// ignore_for_file: deprecated_member_use
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/aplicacion_notekat.dart';
import 'package:notekat/dominio/coloreado_codigo.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';
import 'package:notekat/interfaz/edicion/controlador_texto_nota.dart';
import 'package:notekat/interfaz/edicion/resaltado_markdown.dart';
import 'package:notekat/interfaz/tema_aplicacion.dart';

import 'soporte/repositorio_memoria.dart';

List<(String, ParteMarkdown)> partes(String texto) => [
  for (final t in ResaltadoMarkdown.analizar(texto))
    (texto.substring(t.inicio, t.fin), t.parte),
];

double contraste(Color a, Color b) {
  final (x, y) = (a.computeLuminance(), b.computeLuminance());
  return ((x > y ? x : y) + .05) / ((x > y ? y : x) + .05);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GestorIdiomas.instancia.cargar());

  test('Reconoce cada parte del Markdown', () {
    expect(partes('# Título'), [('# Título', ParteMarkdown.encabezado)]);
    expect(partes('---'), [('---', ParteMarkdown.separador)]);
    expect(partes('* **IP**: `1.2` x'), [
      ('*', ParteMarkdown.marca),
      ('`1.2`', ParteMarkdown.codigo),
      ('**IP**', ParteMarkdown.negrita),
    ]);
    expect(partes('- [x] hecho'), [('- [x]', ParteMarkdown.marca)]);
    expect(partes('12. *uno* y ~~dos~~'), [
      ('12.', ParteMarkdown.marca),
      ('~~dos~~', ParteMarkdown.tachado),
      ('*uno*', ParteMarkdown.cursiva),
    ]);
    expect(partes('> cita'), [('> cita', ParteMarkdown.cita)]);
    expect(
      partes('a [[Nota|b]] [c](https://d.es/a_b_c) #eti https://x.y/_z_'),
      [
        ('[[Nota|b]]', ParteMarkdown.enlace),
        ('[c](https://d.es/a_b_c)', ParteMarkdown.enlace),
        ('https://x.y/_z_', ParteMarkdown.enlace),
        ('#eti', ParteMarkdown.etiqueta),
      ],
    );
  });

  test('No interpreta código, escapes ni texto normal', () {
    expect(partes('`**no** #no`').single.$2, ParteMarkdown.codigo);
    expect(partes('```\n# no\n- no\n```\n# sí').map((p) => p.$2), [
      ...List.filled(4, ParteMarkdown.codigo),
      ParteMarkdown.encabezado,
    ]);
    expect(partes(r'\*no\* nombre_de_archivo 2 * 3 * 4 #'), isEmpty);
    expect(partes('#no-es-titulo').single.$2, ParteMarkdown.etiqueta);
    expect(partes('a' * (ResaltadoMarkdown.limite + 1)), isEmpty);
  });

  test('Una nota larga se analiza sin demora', () {
    final reloj = Stopwatch()..start();
    ResaltadoMarkdown.analizar('* **a** `b` [[c]] *d* _e_\n' * 5000);
    ResaltadoMarkdown.analizar('${'`*_[' * 900}\n' * 10);
    expect(reloj.elapsedMilliseconds, lessThan(3000));
  });

  group('Código en colores', () {
    List<(String, TipoFicha)> codigo(String texto) => [
      for (final t in ResaltadoMarkdown.analizarConCodigo(texto).codigo)
        (texto.substring(t.inicio, t.fin), t.tipo),
    ];

    test('en los bloques con un lenguaje conocido, vallas aparte', () {
      const texto = 'a\n```python\ndef uno():\n    # nota\n```\nfin "x"';
      final partes = codigo(texto);
      expect(partes.map((p) => p.$1).join(), 'def uno():\n    # nota\n');
      expect(partes, contains(('def', TipoFicha.palabraClave)));
      expect(partes, contains(('# nota', TipoFicha.comentario)));
      expect(codigo('```\ndef uno()\n```'), isEmpty);
      expect(codigo('```raro\ndef uno()\n```'), isEmpty);
      expect(codigo('```python'), isEmpty);
      expect(codigo('```python\n```'), isEmpty);
    });

    test('mientras se escribe, sin cerrar el bloque', () {
      expect(codigo('~~~ js\nconst a').first, (
        'const',
        TipoFicha.palabraClave,
      ));
    });

    test('dos bloques iguales, cada uno en su sitio', () {
      const bloque = '```js\nconst a = 1;\n```\n';
      final tramos = ResaltadoMarkdown.analizarConCodigo('$bloque$bloque')
          .codigo;
      final mitad = tramos.length ~/ 2;
      for (var i = 0; i < mitad; i++) {
        expect(tramos[i + mitad].inicio, tramos[i].inicio + bloque.length);
        expect(tramos[i + mitad].tipo, tramos[i].tipo);
      }
    });

    testWidgets('en el editor, con y sin vista viva; no en sobrio', (p) async {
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
      const texto = '```js\nconst a = 1;\n```';
      final control = ControladorTextoNota(text: texto);
      addTearDown(control.dispose);
      List<TextSpan> trozos() {
        final raiz = control.buildTextSpan(
          context: contexto,
          withComposing: false,
        );
        expect(raiz.toPlainText(), texto);
        return raiz.children!.cast<TextSpan>();
      }

      final clave = TemaAplicacion.estilosCodigo(
        contexto,
      )[TipoFicha.palabraClave]!.color;
      Color? deConst() =>
          trozos().firstWhere((s) => s.text == 'const').style!.color;
      expect(deConst(), clave);
      control.vistaViva = true;
      expect(deConst(), clave);
      control
        ..vistaViva = false
        ..esquema = 'sobrio';
      expect(trozos().every((s) => s.style?.color != clave), isTrue);
    });
  });

  testWidgets('Los colores se leen en todos los temas', (p) async {
    for (final brillo in Brightness.values) {
      for (final tema in TemaAplicacion.semillas.keys) {
        late BuildContext contexto;
        await p.pumpWidget(
          Theme(
            data: TemaAplicacion.build(brillo, tema: tema),
            child: Builder(
              builder: (c) {
                contexto = c;
                return const SizedBox();
              },
            ),
          ),
        );
        final fondo = Theme.of(contexto).colorScheme.surface;
        for (final clave in EsquemaEditor.todos.keys) {
          for (final e in EsquemaEditor.estilos(contexto, clave).entries) {
            final color = e.value.color;
            if (color == null) continue;
            expect(
              contraste(color, fondo),
              greaterThanOrEqualTo(4.5),
              reason: '$clave ${e.key.name} $tema ${brillo.name}',
            );
          }
        }
      }
    }
  });

  testWidgets('Conserva texto, búsqueda y composición', (p) async {
    late BuildContext contexto;
    await p.pumpWidget(
      MaterialApp(
        theme: TemaAplicacion.build(Brightness.light),
        home: Builder(
          builder: (c) {
            contexto = c;
            return const SizedBox();
          },
        ),
      ),
    );
    const texto = '# Uno **dos** 😀\n- `tres`\n';
    final control = ControladorTextoNota(text: texto);
    addTearDown(control.dispose);
    TextSpan construir() =>
        control.buildTextSpan(context: contexto, withComposing: true);
    expect(construir().toPlainText(), texto);
    control.buscar('dos', distinguirMayusculas: false);
    control.value = control.value.copyWith(
      composing: const TextRange(start: 2, end: 5),
    );
    final hijos = construir().children!.cast<TextSpan>();
    expect(construir().toPlainText(), texto);
    expect(
      hijos.firstWhere((h) => h.text == 'dos').style!.backgroundColor,
      isNotNull,
    );
    final compuesto = hijos.firstWhere((h) => h.text == 'Uno').style!;
    expect(compuesto.decoration, TextDecoration.underline);
    expect(compuesto.color, isNotNull);
    control
      ..esquema = 'ninguno'
      ..buscar('', distinguirMayusculas: false)
      ..clearComposing();
    expect(construir().children!.single.style, isNull);
  });

  testWidgets('El esquema se elige en Opciones y llega al editor', (p) async {
    p.view.devicePixelRatio = 1;
    p.view.physicalSize = const Size(1280, 1100);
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

    c.crearNota(titulo: 'Servidor');
    c.cambiarModoEditor(ModoEditor.editar);
    await p.pumpAndSettle();
    final campo = find.byKey(const Key('markdown-editor'));
    await p.enterText(
      campo,
      '# Resumen de sesión\n\nEste documento resume los *cambios* y ~~fallos~~.\n\n---\n\n'
      '## 1. Datos del servidor\n* **IP del servidor**: `192.0.2.10`\n'
      '* **Usuario principal**: `debian`\n- [x] Revisado [[Guía de Markdown]] #servidor\n\n'
      '> Más en https://ejemplo.es\n\n```\nsudo systemctl restart nginx\n```\n',
    );
    await captura('colores_vivo');
    final control =
        p.widget<TextField>(campo).controller! as ControladorTextoNota;
    expect(control.esquema, 'vivo');
    await p.tap(find.byTooltip('Opciones'));
    await p.pumpAndSettle();
    final opcion = find.byKey(const ValueKey('colores-editor-atardecer'));
    await p.ensureVisible(opcion);
    await p.pumpAndSettle();
    await p.tap(opcion);
    await captura('colores_opciones');
    expect(c.preferencias['colores_editor'], 'atardecer');
    c.configurar('apariencia', 'oscuro');
    await p.tap(find.byTooltip('Notas'));
    await captura('colores_oscuro');
    expect(
      (p.widget<TextField>(campo).controller! as ControladorTextoNota).esquema,
      'atardecer',
    );
    expect(p.takeException(), isNull);
  });
}
