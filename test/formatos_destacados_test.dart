// ignore_for_file: deprecated_member_use
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/aplicacion_notekat.dart';
import 'package:notekat/dominio/adjunto.dart';
import 'package:notekat/dominio/aviso_destacado.dart';
import 'package:notekat/dominio/casillas.dart';
import 'package:notekat/dominio/color_resaltado.dart';
import 'package:notekat/dominio/formatos_markdown.dart';
import 'package:notekat/dominio/nota.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';
import 'package:notekat/interfaz/componentes/aviso_lectura.dart';
import 'package:notekat/interfaz/edicion/operaciones_markdown.dart';
import 'package:notekat/interfaz/edicion/resaltado_markdown.dart';
import 'package:notekat/interfaz/tema_aplicacion.dart';
import 'package:notekat/plugins/ajustes_exportacion.dart';
import 'package:notekat/plugins/plugin_exportacion.dart';

import 'soporte/repositorio_memoria.dart';

final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

md.Element _primero(String texto, String etiqueta) {
  md.Element? hallado;
  void visitar(md.Node nodo) {
    if (nodo is! md.Element || hallado != null) return;
    if (nodo.tag == etiqueta) {
      hallado = nodo;
      return;
    }
    nodo.children?.forEach(visitar);
  }

  FormatosMarkdown.analizar(texto).forEach(visitar);
  return hallado!;
}

TextEditingValue _con(String texto, int inicio, [int? fin]) => TextEditingValue(
  text: texto,
  selection: TextSelection(baseOffset: inicio, extentOffset: fin ?? inicio),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(GestorIdiomas.instancia.cargar);
  setUp(() => GestorIdiomas.instancia.actual = 'es');

  group('Colores del resaltado', () {
    test('el círculo elige el color y no se lee', () {
      for (final color in ColorResaltado.values) {
        final marca = _primero('Uno ==${color.signo}dos== tres.', 'mark');
        expect(marca.textContent, 'dos', reason: color.name);
        expect(marca.attributes['class'], color.name);
      }
      expect(_primero('==dos==', 'mark').attributes['class'], isNull);
      // Con otro formato dentro, y con el círculo a solas.
      final mixta = _primero('==🟢**dos** y tres==', 'mark');
      expect(mixta.textContent, 'dos y tres');
      expect(mixta.attributes['class'], 'verde');
      expect(_primero('==🟢==', 'mark').textContent, '🟢');
    });

    test('ni la lista de notas ni «Quitar formato» lo dejan a la vista', () {
      final nota = Nota(
        id: 'a',
        titulo: 'A',
        contenido: '==🔴Urgente== hoy.\n\n> [!warning]- Ojo\n> Con esto.',
        creadaEl: DateTime(2026),
        modificadaEl: DateTime(2026),
      );
      expect(nota.extracto, 'Urgente hoy. Ojo Con esto.');
      expect(
        OperacionesMarkdown.quitarFormato(_con('Es ==🔴ya== hoy', 0)).text,
        'Es ya hoy',
      );
      expect(
        OperacionesMarkdown.quitarFormato(_con('Es ==🔴ya== hoy', 7, 9)).text,
        'Es ya hoy',
      );
    });

    test('resaltar pone, cambia y quita', () {
      final azul = OperacionesMarkdown.resaltar(
        _con('Es ya hoy', 3, 5),
        'texto',
        color: ColorResaltado.azul,
      );
      expect(azul.text, 'Es ==🔵ya== hoy');
      expect(azul.selection.textInside(azul.text), 'ya');
      final rojo = OperacionesMarkdown.resaltar(
        azul,
        'texto',
        color: ColorResaltado.rojo,
      );
      expect(rojo.text, 'Es ==🔴ya== hoy');
      // El amarillo es el de siempre: se escribe sin círculo.
      final amarillo = OperacionesMarkdown.resaltar(
        rojo,
        'texto',
        color: ColorResaltado.amarillo,
      );
      expect(amarillo.text, 'Es ==ya== hoy');
      expect(OperacionesMarkdown.resaltar(rojo, 'texto').text, 'Es ya hoy');
      expect(
        OperacionesMarkdown.resaltar(
          rojo,
          'texto',
          color: ColorResaltado.rojo,
        ).text,
        'Es ya hoy',
      );
      // Entre dos resaltados no se está en ninguno.
      expect(
        OperacionesMarkdown.resaltar(_con('==a== b ==c==', 6, 7), 'x').text,
        '==a== ==b== ==c==',
      );
    });

    test('la vista viva oculta el círculo con los signos', () {
      final vivo = ResaltadoMarkdown.analizarVivo('Es ==🔴ya== hoy');
      expect(vivo.marcas, [(inicio: 3, fin: 7), (inicio: 9, fin: 11)]);
    });
  });

  group('Avisos destacados', () {
    test('toman su clase, su título y lo que se pliega', () {
      final aviso = _primero(
        '> [!consejo]- Un **buen** consejo\n> Primera línea.\n>\n> - Punto',
        'blockquote',
      );
      expect(aviso.attributes[CitaOAviso.atributo], 'consejo');
      expect(aviso.attributes[CitaOAviso.plegado], '-');
      expect(aviso.children!.first.textContent, 'Un buen consejo');
      expect((aviso.children![1] as md.Element).tag, 'p');
      expect((aviso.children![2] as md.Element).tag, 'ul');
    });

    test('sin título llevan el de su clase, en el idioma de la aplicación', () {
      expect(
        _primero('> [!warning]\n> Ojo.', 'blockquote').textContent,
        startsWith('Atención'),
      );
      GestorIdiomas.instancia.actual = 'en';
      expect(
        _primero('> [!atención]\n> Ojo.', 'blockquote').textContent,
        startsWith('Warning'),
      );
      // Una palabra que nadie conoce se ve como una nota.
      expect(ClaseAviso.de('inventada'), ClaseAviso.nota);
    });

    test('una cita de siempre no cambia', () {
      for (final texto in [
        '> Una cita\nque sigue',
        '> [enlace](https://ejemplo.es)',
        '> a\n> ---',
        '> [!] nada',
      ]) {
        expect(
          _primero(texto, 'blockquote').attributes,
          isEmpty,
          reason: texto,
        );
      }
    });

    test('sus casillas se cuentan en el orden de la nota', () {
      const texto =
          '- [ ] uno\n\n> [!todo] Pendiente\n> - [ ] dos\n> - [x] tres\n\n- [ ] cuatro';
      expect(Casillas.estados(texto), [false, false, true, false]);
      expect(Casillas.alternar(texto, 1), contains('> - [x] dos'));
    });

    test('se insertan con lo seleccionado o con un texto que cambiar', () {
      final vacio = OperacionesMarkdown.aviso(
        _con('Antes', 5),
        'tip',
        'Escribe',
      );
      expect(vacio.text, 'Antes\n\n> [!tip]\n> Escribe\n\n');
      expect(vacio.selection.textInside(vacio.text), 'Escribe');
      final elegido = OperacionesMarkdown.aviso(
        _con('uno\ndos', 0, 7),
        'note',
        'x',
      );
      expect(elegido.text, startsWith('> [!note]\n> uno\n> dos'));
    });
  });

  Future<ControladorBoveda> abrir(
    WidgetTester p,
    String contenido, {
    String apariencia = 'claro',
    ModoEditor modo = ModoEditor.leer,
    List<Adjunto> adjuntos = const [],
    Size tamano = const Size(1200, 900),
  }) async {
    p.view.devicePixelRatio = 1;
    p.view.physicalSize = tamano;
    addTearDown(p.view.reset);
    final c = ControladorBoveda(RepositorioMemoria());
    addTearDown(c.dispose);
    await c.inicializar();
    c.configurar('apariencia', apariencia);
    c.registrarAdjuntos(adjuntos);
    c.crearNota(titulo: 'Prueba', contenido: contenido);
    c.cambiarModoEditor(modo);
    await p.pumpWidget(AplicacionNotekat(controller: c));
    await p.pumpAndSettle();
    return c;
  }

  testWidgets('La lectura dibuja el aviso y marca sus casillas', (p) async {
    final c = await abrir(
      p,
      '- [ ] fuera\n\n> [!tip] Antes de salir\n> - [ ] Cerrar la llave\n',
    );
    final aviso = find.byType(AvisoLectura);
    expect(aviso, findsOneWidget);
    expect(p.widget<AvisoLectura>(aviso).clase, ClaseAviso.consejo);
    expect(find.textContaining('[!tip]'), findsNothing);
    await p.tap(
      find.descendant(
        of: aviso,
        matching: find.byIcon(Icons.check_box_outline_blank),
      ),
    );
    await p.pumpAndSettle();
    expect(c.notaSeleccionada!.contenido, contains('> - [x] Cerrar la llave'));
    expect(c.notaSeleccionada!.contenido, contains('- [ ] fuera'));
    expect(p.takeException(), isNull);
  });

  testWidgets('El que se escribe con guion empieza plegado', (p) async {
    await abrir(p, '> [!note]- Solución\n> Era el cable.\n');
    expect(
      find.textContaining('Era el cable', findRichText: true),
      findsNothing,
    );
    await p.tap(find.byType(AvisoLectura));
    await p.pumpAndSettle();
    expect(
      find.textContaining('Era el cable', findRichText: true),
      findsWidgets,
    );
  });

  testWidgets('La lectura usa el color del resaltado', (p) async {
    await abrir(p, 'Uno ==🔵dos== tres.');
    final contexto = p.element(find.byType(Scaffold).first);
    final azul = TemaAplicacion.resaltado(contexto, ColorResaltado.azul);
    var hallado = false;
    for (final texto in p.widgetList<RichText>(find.byType(RichText))) {
      texto.text.visitChildren((tramo) {
        if (tramo is TextSpan &&
            tramo.text == 'dos' &&
            tramo.style?.backgroundColor == azul) {
          hallado = true;
        }
        return true;
      });
    }
    expect(hallado, isTrue);
  });

  testWidgets('El panel del teléfono resalta en color', (p) async {
    final c = await abrir(
      p,
      'Hola',
      modo: ModoEditor.editar,
      tamano: const Size(390, 844),
    );
    await p.showKeyboard(find.byKey(const Key('markdown-editor')));
    p.view.viewInsets = const FakeViewPadding(bottom: 300);
    await p.pumpAndSettle();
    await p.tap(find.byKey(const Key('formato-mas')));
    p.view.resetViewInsets();
    await p.pumpAndSettle();
    await p.tap(find.byKey(const ValueKey('panel-color-Verde')));
    await p.pumpAndSettle();
    expect(c.notaSeleccionada!.contenido, contains('==🟢'));
    expect(p.takeException(), isNull);
  });

  testWidgets('Una imagen con #invert se da la vuelta solo en oscuro', (
    p,
  ) async {
    final imagen = Adjunto.crear('plano.png', Uint8List.fromList(_png));
    final texto = '![Plano](${imagen.enlace}#invert)';
    await abrir(p, texto, adjuntos: [imagen]);
    expect(find.byType(Image), findsWidgets);
    expect(find.byKey(const Key('imagen-invertida')), findsNothing);
    await p.pumpWidget(const SizedBox());
    final c = await abrir(p, texto, adjuntos: [imagen], apariencia: 'oscuro');
    expect(find.byKey(const Key('imagen-invertida')), findsOneWidget);
    expect(c.notaSeleccionada!.idsAdjuntos, {imagen.id});
    expect(c.notaSeleccionada!.extracto, 'Plano');
  });

  test('Los colores y los avisos salen al exportar', () async {
    final imagen = Adjunto.crear('plano.png', Uint8List.fromList(_png));
    final nota = Nota(
      id: 'a',
      titulo: 'A',
      contenido:
          '==🔵azul== y ==normal==\n\n> [!danger] Cuidado\n> Quema.\n\n'
          '![Plano](${imagen.enlace}#invert)',
      creadaEl: DateTime(2026),
      modificadaEl: DateTime(2026),
    );
    final plugin = PluginExportacion();
    final html = await plugin.exportar(
      [nota],
      FormatoExportacion.html,
      adjuntos: [imagen],
    );
    expect(html.bytes, isNotEmpty);
    for (final formato in [FormatoExportacion.pdf, FormatoExportacion.docx]) {
      final archivo = await plugin.exportar(
        [nota],
        formato,
        adjuntos: [imagen],
      );
      expect(archivo.bytes, isNotEmpty, reason: formato.name);
    }
    final suelta = await plugin.exportar(
      [nota.copiar(contenido: '==🔵azul==\n\n> [!danger] Cuidado\n> Quema.')],
      FormatoExportacion.html,
      ajustes: const AjustesExportacion(),
    );
    final texto = utf8.decode(suelta.bytes);
    expect(texto, contains('<mark class="azul">azul</mark>'));
    expect(texto, contains('mark.azul{background:#C2DFFF}'));
    expect(texto, isNot(contains('mark.rojo')));
    expect(texto, contains('<blockquote class="aviso peligro">'));
    expect(texto, contains('<strong>Cuidado</strong>'));
  });
}
