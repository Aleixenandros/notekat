// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/aplicacion_notekat.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';
import 'package:notekat/interfaz/edicion/autocompletado.dart';

import 'soporte/repositorio_memoria.dart';

TextEditingValue _valor(String texto) {
  // La barra vertical «¦» marca el cursor.
  final cursor = texto.indexOf('¦');
  return TextEditingValue(
    text: texto.replaceFirst('¦', ''),
    selection: TextSelection.collapsed(offset: cursor),
  );
}

void main() {
  group('Disparo', () {
    test('Tras [[ se ofrece una nota con lo ya escrito', () {
      final disparo = Autocompletado.disparo(_valor('Mira [[Rece¦ y sigue'))!;
      expect(disparo.tipo, TipoSugerencia.nota);
      expect(disparo.consulta, 'Rece');
      expect(disparo.inicio, 7);
      expect(Autocompletado.disparo(_valor('[[¦'))!.consulta, '');
    });

    test('Un enlace cerrado o con alias ya no se completa', () {
      expect(Autocompletado.disparo(_valor('[[Nota]]¦')), isNull);
      expect(Autocompletado.disparo(_valor('[[Nota|ali¦')), isNull);
      expect(
        Autocompletado.disparo(_valor('[[Nota]] y [[Ot¦'))!.consulta,
        'Ot',
      );
    });

    test('Tras # se ofrece una etiqueta, pero no en un título vacío', () {
      final disparo = Autocompletado.disparo(_valor('Idea #proy¦'))!;
      expect(disparo.tipo, TipoSugerencia.etiqueta);
      expect(disparo.consulta, 'proy');
      expect(disparo.inicio, 6);
      expect(Autocompletado.disparo(_valor('#¦')), isNull);
      expect(Autocompletado.disparo(_valor('## Tít¦')), isNull);
      expect(Autocompletado.disparo(_valor('https://a.b/c#frag¦')), isNull);
      expect(
        Autocompletado.disparo(_valor('## Título #eti¦'))!.consulta,
        'eti',
      );
    });

    test('Dentro del código no se sugiere nada', () {
      expect(Autocompletado.disparo(_valor('Usa `[[lis¦` así')), isNull);
      expect(Autocompletado.disparo(_valor('```\n#include¦\n```')), isNull);
      expect(
        Autocompletado.disparo(_valor('```\nx\n```\n#fuera¦'))!.consulta,
        'fuera',
      );
    });

    test('Con texto seleccionado no hay sugerencias', () {
      expect(
        Autocompletado.disparo(
          const TextEditingValue(
            text: '[[Nota',
            selection: TextSelection(baseOffset: 2, extentOffset: 6),
          ),
        ),
        isNull,
      );
    });
  });

  group('Filtro', () {
    test('Primero las que empiezan igual, sin distinguir acentos', () {
      expect(
        Autocompletado.filtrar([
          'Mi café',
          'Cafetería',
          'Té',
          'CAFÉ solo',
        ], 'cafe'),
        ['Cafetería', 'CAFÉ solo', 'Mi café'],
      );
      expect(
        Autocompletado.filtrar(['Lista de la compra', 'Otra'], 'compra lista'),
        ['Lista de la compra'],
      );
    });

    test('Sin consulta se conserva el orden y se limita la cantidad', () {
      final titulos = [for (var i = 0; i < 20; i++) 'Nota $i'];
      expect(
        Autocompletado.filtrar(titulos, ''),
        titulos.take(Autocompletado.maximo),
      );
    });
  });

  group('Aceptar', () {
    test('Un enlace se cierra y el cursor queda detrás', () {
      final valor = _valor('Ver [[rec¦ hoy');
      final nuevo = Autocompletado.aceptar(
        valor,
        Autocompletado.disparo(valor)!,
        'Recetas',
      );
      expect(nuevo.text, 'Ver [[Recetas]] hoy');
      expect(nuevo.selection.extentOffset, 'Ver [[Recetas]]'.length);
    });

    test('Si ya está cerrado no se duplican los corchetes', () {
      final valor = _valor('[[rec¦]]');
      final nuevo = Autocompletado.aceptar(
        valor,
        Autocompletado.disparo(valor)!,
        'Recetas',
      );
      expect(nuevo.text, '[[Recetas]]');
      expect(nuevo.selection.extentOffset, 11);
    });

    test('Una etiqueta sustituye a lo escrito', () {
      final valor = _valor('Algo #pro¦.');
      final nuevo = Autocompletado.aceptar(
        valor,
        Autocompletado.disparo(valor)!,
        'proyectos/casa',
      );
      expect(nuevo.text, 'Algo #proyectos/casa.');
      expect(nuevo.selection.extentOffset, 'Algo #proyectos/casa'.length);
    });
  });

  group('En el editor', () {
    setUpAll(() => GestorIdiomas.instancia.cargar());

    Future<ControladorBoveda> preparar(WidgetTester p) async {
      p.view.devicePixelRatio = 1;
      p.view.physicalSize = const Size(1280, 800);
      addTearDown(p.view.reset);
      GestorIdiomas.instancia.actual = 'es';
      final c = ControladorBoveda(RepositorioMemoria());
      await c.inicializar();
      addTearDown(c.dispose);
      for (final nota in c.notas.toList()) {
        c.enviarPapelera(nota.id);
      }
      c.crearNota(titulo: 'Recetas de invierno', contenido: 'Sopa #cocina');
      c.crearNota(titulo: 'Viaje a Soria', contenido: '#viajes/soria');
      c.crearNota(titulo: 'Diario');
      await p.pumpWidget(AplicacionNotekat(controller: c));
      await p.pumpAndSettle();
      await p.tap(find.byKey(const Key('markdown-editor')));
      await p.pumpAndSettle();
      return c;
    }

    final lista = find.byKey(const Key('sugerencias-editor'));

    testWidgets('[[ ofrece las demás notas y Intro inserta el enlace', (
      p,
    ) async {
      final c = await preparar(p);
      await p.enterText(find.byKey(const Key('markdown-editor')), 'Ver [[');
      await p.pumpAndSettle();
      expect(lista, findsOneWidget);
      expect(
        find.descendant(of: lista, matching: find.text('Viaje a Soria')),
        findsOneWidget,
      );
      // La propia nota no se ofrece a sí misma.
      expect(
        find.descendant(of: lista, matching: find.text('Diario')),
        findsNothing,
      );

      await p.enterText(find.byKey(const Key('markdown-editor')), 'Ver [[rec');
      await p.pumpAndSettle();
      expect(
        find.descendant(of: lista, matching: find.text('Viaje a Soria')),
        findsNothing,
      );
      await p.sendKeyEvent(LogicalKeyboardKey.enter);
      await p.pumpAndSettle();
      expect(c.notaSeleccionada!.contenido, 'Ver [[Recetas de invierno]]');
      expect(lista, findsNothing);
    });

    testWidgets('Las flechas eligen, Escape cierra y un clic también inserta', (
      p,
    ) async {
      final c = await preparar(p);
      final editor = find.byKey(const Key('markdown-editor'));
      await p.enterText(editor, '[[');
      await p.pumpAndSettle();
      final ofrecidas = [
        for (final texto in p.widgetList<Text>(
          find.descendant(of: lista, matching: find.byType(Text)),
        ))
          texto.data!,
      ];
      expect(
        ofrecidas,
        unorderedEquals(['Recetas de invierno', 'Viaje a Soria']),
      );
      await p.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await p.pumpAndSettle();
      await p.sendKeyEvent(LogicalKeyboardKey.tab);
      await p.pumpAndSettle();
      expect(c.notaSeleccionada!.contenido, '[[${ofrecidas[1]}]]');

      await p.enterText(editor, '[[');
      await p.pumpAndSettle();
      expect(lista, findsOneWidget);
      await p.sendKeyEvent(LogicalKeyboardKey.escape);
      await p.pumpAndSettle();
      expect(lista, findsNothing);
      // Cerrada a mano, no reaparece al seguir escribiendo ahí.
      await p.enterText(editor, '[[v');
      await p.pumpAndSettle();
      expect(lista, findsNothing);

      await p.enterText(editor, '');
      await p.pumpAndSettle();
      await p.enterText(editor, 'a [[');
      await p.pumpAndSettle();
      await p.tap(
        find.descendant(of: lista, matching: find.text('Viaje a Soria')),
      );
      await p.pumpAndSettle();
      expect(c.notaSeleccionada!.contenido, 'a [[Viaje a Soria]]');
      expect(lista, findsNothing);
    });

    testWidgets('# ofrece las etiquetas existentes y se puede desactivar', (
      p,
    ) async {
      final c = await preparar(p);
      final editor = find.byKey(const Key('markdown-editor'));
      await p.enterText(editor, 'Plan #via');
      await p.pumpAndSettle();
      expect(
        find.descendant(of: lista, matching: find.text('viajes/soria')),
        findsOneWidget,
      );
      await p.sendKeyEvent(LogicalKeyboardKey.enter);
      await p.pumpAndSettle();
      expect(c.notaSeleccionada!.contenido, 'Plan #viajes/soria');
      expect(lista, findsNothing);

      c.configurar('sugerencias_editor', false);
      await p.enterText(editor, 'Plan #coc');
      await p.pumpAndSettle();
      expect(lista, findsNothing);
    });
  });
}
