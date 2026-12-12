// ignore_for_file: deprecated_member_use
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/aplicacion_notekat.dart';
import 'package:notekat/dominio/boveda.dart';
import 'package:notekat/dominio/destino_enlace.dart';
import 'package:notekat/dominio/formatos_markdown.dart';
import 'package:notekat/dominio/mencion_enlace.dart';
import 'package:notekat/dominio/nota.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';
import 'package:notekat/interfaz/componentes/lectura_markdown.dart';
import 'package:notekat/interfaz/componentes/nota_incrustada.dart';
import 'package:notekat/interfaz/edicion/autocompletado.dart';
import 'package:notekat/plugins/plugin_exportacion.dart';

import 'soporte/repositorio_memoria.dart';

Nota nota(String id, String titulo, String contenido) => Nota(
  id: id,
  titulo: titulo,
  contenido: contenido,
  creadaEl: DateTime(2026),
  modificadaEl: DateTime(2026),
);

Future<ControladorBoveda> controlador(
  List<Nota> notas, {
  String? seleccionada,
}) async {
  final c = ControladorBoveda(
    RepositorioMemoria()
      ..guardada = Boveda(
        notas: notas,
        idSeleccionada: seleccionada ?? notas.first.id,
      ),
  );
  await c.inicializar();
  addTearDown(c.dispose);
  return c;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GestorIdiomas.instancia.cargar());

  group('Destinos con sección', () {
    test('Se prueba el título entero y después cada «#»', () {
      expect(DestinoEnlace.lecturas('Nota#Sección'), [
        (nota: 'Nota#Sección', seccion: null),
        (nota: 'Nota', seccion: 'Sección'),
      ]);
      expect(DestinoEnlace.lecturas(' C# '), [(nota: 'C#', seccion: null)]);
      expect(DestinoEnlace.lecturas('#Plan').last, (nota: '', seccion: 'Plan'));
      expect(DestinoEnlace.lecturas('A#B#C').skip(1).toList(), [
        (nota: 'A#B', seccion: 'C'),
        (nota: 'A', seccion: 'B#C'),
      ]);
    });

    test('Un título con «#» gana a partirlo; sin título es la propia', () {
      final notas = {
        'c#': nota('1', 'C#', ''),
        'c': nota('2', 'C', ''),
        'diario': nota('3', 'Diario', ''),
      };
      Nota? buscar(String titulo) => notas[titulo.toLowerCase()];
      expect(DestinoEnlace.resolver('C#', buscar)?.nota.id, '1');
      final seccion = DestinoEnlace.resolver('diario#Lunes', buscar)!;
      expect((seccion.nota.id, seccion.seccion), ('3', 'Lunes'));
      final propia = DestinoEnlace.resolver(
        '#Lunes',
        buscar,
        origen: notas['c'],
      )!;
      expect((propia.nota.id, propia.seccion), ('2', 'Lunes'));
      expect(DestinoEnlace.resolver('Nada#Lunes', buscar), isNull);
    });

    test('El título de una nota nueva quita la sección si la hay', () {
      expect(DestinoEnlace.tituloNuevo('Nueva#Idea'), 'Nueva');
      expect(DestinoEnlace.tituloNuevo('C# avanzado'), 'C# avanzado');
      expect(DestinoEnlace.tituloNuevo('C#'), 'C#');
      expect(DestinoEnlace.tituloNuevo('#Idea'), '#Idea');
    });

    test('La sección se encuentra sin marcas ni tildes y acaba a su nivel', () {
      final n = nota(
        'n',
        'N',
        '# Inicio\nuno\n## **Plan de acción:**\ndos\n### Detalle\ntres\n'
            '## Otra\ncuatro\n',
      );
      expect(DestinoEnlace.encabezado(n, 'plan de accion')?.level, 2);
      expect(
        DestinoEnlace.textoSeccion(n, 'Plan de acción'),
        '## **Plan de acción:**\ndos\n### Detalle\ntres',
      );
      expect(DestinoEnlace.textoSeccion(n, 'Otra'), '## Otra\ncuatro');
      expect(DestinoEnlace.textoSeccion(n, 'No está'), isNull);
    });

    test('Renombrar conserva la sección y el alias', () {
      expect(
        SintaxisEnlaceInterno.renombrarDestinos(
          'Ver [[Viejo#Plan]], [[viejo#Plan|aquí]], [[Viejo]] y [[#Plan]].',
          {'Viejo': 'Nuevo'},
        ),
        'Ver [[Nuevo#Plan]], [[Nuevo#Plan|aquí]], [[Nuevo]] y [[#Plan]].',
      );
    });

    test('Un enlace a una sección cuenta como mención de la nota', () {
      expect(
        SintaxisEnlaceInterno.menciones('[[Nota#A]] y [[Otra#Nota]]', 'nota'),
        [0],
      );
    });
  });

  group('Menciones sin enlazar', () {
    test(
      'Solo palabras sueltas, sin tildes ni mayúsculas, fuera de enlaces',
      () {
        const fuente =
            'El proyecto Alfa va bien. [[Proyecto Alfa]] ya enlazado.\n'
            '`proyecto alfa` en código y [proyecto alfa](https://x.es).\n'
            'Proyecto Alfaro no cuenta, PROYECTO ÁLFA sí.\n'
            '```\nProyecto Alfa\n```\n';
        final posiciones = MencionesSinEnlazar.buscar(fuente, 'Proyecto Alfa');
        expect(posiciones, hasLength(2));
        expect(
          fuente.substring(posiciones.first, posiciones.first + 13),
          'proyecto Alfa',
        );
        expect(
          fuente.substring(posiciones.last, posiciones.last + 13),
          'PROYECTO ÁLFA',
        );
        expect(MencionesSinEnlazar.buscar('Yo y yo', 'Yo'), isEmpty);
      },
    );

    test('Enlazar conserva lo escrito como texto del enlace', () {
      expect(
        MencionesSinEnlazar.enlazar('Ver Diario hoy', 4, 'Diario'),
        'Ver [[Diario]] hoy',
      );
      expect(
        MencionesSinEnlazar.enlazar('ver diario hoy', 4, 'Diario'),
        'ver [[Diario|diario]] hoy',
      );
      expect(MencionesSinEnlazar.enlazar('Ver otro hoy', 4, 'Diario'), isNull);
    });

    test('El extracto señala el texto mencionado', () {
      const fuente = '- [ ] Llamar por el [[Otro]] y el proyecto Alfa.';
      final i = fuente.indexOf('proyecto');
      final mencion = MencionEnlace.extraer(fuente, i, longitud: 13);
      expect(mencion.texto, 'Llamar por el Otro y el proyecto Alfa.');
      expect(
        mencion.texto.substring(mencion.inicio, mencion.fin),
        'proyecto Alfa',
      );
    });

    test('El controlador las busca y las enlaza', () async {
      final c = await controlador([
        nota('d', 'Diario', 'Hoy.'),
        nota('a', 'A', 'Escribí en el diario. Y [[Diario]].'),
        nota('b', 'B', 'Nada que ver.'),
      ]);
      final destino = c.notaPorId('d')!;
      final halladas = c.mencionesSinEnlazar(destino);
      expect(halladas.map((h) => h.nota.id), ['a']);
      expect(
        c.enlazarMencion('a', halladas.single.posiciones.single, destino),
        isTrue,
      );
      expect(
        c.notaPorId('a')!.contenido,
        'Escribí en el [[Diario|diario]]. Y [[Diario]].',
      );
      expect(c.mencionesSinEnlazar(destino), isEmpty);
      expect(c.enlazarMencion('a', 0, destino), isFalse);
    });
  });

  group('En la bóveda', () {
    test('Los enlaces a una sección cuentan como entrantes', () async {
      final c = await controlador([
        nota('d', 'Destino', '# Plan\nAlgo'),
        nota('o', 'Origen', 'Mira [[Destino#Plan]].'),
        nota('p', 'Propia', '[[#Plan]]'),
      ]);
      expect(c.enlacesEntrantes(c.notaPorId('d')!).map((n) => n.id), ['o']);
    });

    test('Abrir un enlace con sección devuelve dónde empieza', () async {
      final c = await controlador([
        nota('o', 'Origen', 'Mira [[Destino#Plan]].'),
        nota('d', 'Destino', 'Intro\n\n## Plan\nAlgo'),
      ]);
      final offset = c.abrirEnlaceInterno(
        'destino#plan',
        origen: c.notaPorId('o'),
      );
      expect(c.notaSeleccionada!.id, 'd');
      expect(offset, 'Intro\n\n'.length);
      expect(c.abrirEnlaceInterno('Destino#No está'), isNull);
      c.abrirEnlaceInterno('Nueva#Idea');
      expect(c.notaSeleccionada!.titulo, 'Nueva');
    });

    test('Renombrar una nota cambia los enlaces a sus secciones', () async {
      final c = await controlador([
        nota('d', 'Destino', '# Plan'),
        nota('o', 'Origen', '[[Destino#Plan]] y [[Destino]]'),
      ]);
      expect(c.renombrarNota('d', 'Meta'), isNull);
      expect(c.notaPorId('o')!.contenido, '[[Meta#Plan]] y [[Meta]]');
    });
  });

  group('Notas incrustadas', () {
    test('![[Nota]] en su línea es un bloque con el enlace dentro', () {
      final nodos = FormatosMarkdown.analizar(
        'Antes\n![[Destino#Plan]]\nDespués ![[No]] en línea',
      );
      final incrustada = nodos.whereType<md.Element>().singleWhere(
        (n) => n.tag == NotaIncrustada.etiqueta,
      );
      expect(incrustada.attributes['destino'], 'Destino#Plan');
      expect(incrustada.textContent, 'Destino#Plan');
    });

    test('Al exportar queda un párrafo con el enlace a la nota', () async {
      final html = utf8.decode(
        (await const PluginExportacion().exportar([
          nota('o', 'Origen', '![[Destino]]\n\nY [[Destino#Plan|el plan]].'),
          nota('d', 'Destino', '# Plan'),
        ], FormatoExportacion.html)).bytes,
      );
      expect(html, contains('<p><a href="#'));
      expect(html, contains('>Destino</a></p>'));
      expect(html, contains('>el plan</a>'));
      expect(html, isNot(contains('href="#">el plan')));
    });

    test('El PDF también la deja como enlace', () async {
      final archivo = await const PluginExportacion().exportar([
        nota('o', 'Origen', 'Antes\n![[Destino#Plan]]\nDespués'),
        nota('d', 'Destino', '# Plan'),
      ], FormatoExportacion.pdf);
      expect(ascii.decode(archivo.bytes.take(5).toList()), '%PDF-');
    });

    Future<ControladorBoveda> abrir(
      WidgetTester p,
      List<Nota> notas, {
      ModoEditor modo = ModoEditor.leer,
    }) async {
      p.view.devicePixelRatio = 1;
      p.view.physicalSize = const Size(1400, 900);
      addTearDown(p.view.reset);
      GestorIdiomas.instancia.actual = 'es';
      final c = await controlador(notas);
      c.cambiarModoEditor(modo);
      await p.pumpWidget(AplicacionNotekat(controller: c));
      await p.pumpAndSettle();
      return c;
    }

    Finder enMarco(String texto) => find.descendant(
      of: find.byType(MarcoIncrustada),
      matching: find.textContaining(texto, findRichText: true),
    );

    testWidgets('La lectura muestra la nota o la sección y sigue sus cambios', (
      p,
    ) async {
      final c = await abrir(p, [
        nota('o', 'Origen', 'Arriba\n\n![[Destino#Plan]]\n\n![[Falta]]'),
        nota('d', 'Destino', 'Fuera\n\n## Plan\nDentro del plan\n## Otra\nNo'),
      ]);
      expect(enMarco('Dentro del plan'), findsOneWidget);
      expect(enMarco('Fuera'), findsNothing);
      expect(enMarco('No'), findsNothing);
      expect(find.text('«Falta» no existe todavía.'), findsOneWidget);

      c.actualizarContenido('d', 'Fuera\n\n## Plan\nCambiado');
      await p.pumpAndSettle();
      expect(enMarco('Cambiado'), findsOneWidget);
    });

    testWidgets('Una nota que se incluye a sí misma no se repite sin fin', (
      p,
    ) async {
      await abrir(p, [
        nota('a', 'A', 'Soy A\n\n![[B]]\n\n![[A]]'),
        nota('b', 'B', 'Soy B\n\n![[A]]'),
      ]);
      expect(find.byType(MarcoIncrustada), findsNWidgets(3));
      expect(find.text('Ya se muestra más arriba.'), findsNWidgets(2));
      expect(enMarco('Soy B'), findsOneWidget);
    });

    testWidgets('Pulsar el título de la incrustada la abre', (p) async {
      final c = await abrir(p, [
        nota('o', 'Origen', '![[Destino]]'),
        nota('d', 'Destino', 'Hola'),
      ]);
      await p.tap(
        find.descendant(
          of: find.byType(MarcoIncrustada),
          matching: find.text('Destino'),
        ),
      );
      await p.pumpAndSettle();
      expect(c.notaSeleccionada!.id, 'd');
    });

    testWidgets('Un enlace a una sección lleva hasta ella en la lectura', (
      p,
    ) async {
      final relleno = List.generate(80, (i) => 'Párrafo $i.').join('\n\n');
      final c = await abrir(p, [
        nota('o', 'Origen', '[[Destino#Plan]]'),
        nota('d', 'Destino', '$relleno\n\n## Plan\n\nAquí.\n\n$relleno'),
      ]);
      final lectura = find.byType(CuerpoLectura);
      await p.tap(
        find.descendant(
          of: lectura,
          matching: find.text('Destino#Plan', findRichText: true),
        ),
      );
      await p.pumpAndSettle();
      expect(c.notaSeleccionada!.id, 'd');
      final plan = find.descendant(
        of: lectura,
        matching: find.text('Plan', findRichText: true),
      );
      final alto = p.view.physicalSize.height;
      expect(p.getTopLeft(plan).dy, inInclusiveRange(0, alto / 2));
    });

    testWidgets('Las menciones sin enlazar se enlazan desde los detalles', (
      p,
    ) async {
      final c = await abrir(p, [
        nota('d', 'Diario', 'Hoy.'),
        nota('a', 'Apuntes', 'Lo anoté en el diario de ayer.'),
      ], modo: ModoEditor.editar);
      if (find.text('ENLACES ENTRANTES').evaluate().isEmpty) {
        await p.tap(find.byTooltip('Mostrar detalles'));
        await p.pumpAndSettle();
      }
      expect(find.text('Enlazar'), findsNothing);
      await p.tap(find.byKey(const Key('menciones-sin-enlazar')));
      await p.pumpAndSettle();
      expect(
        find.text('Lo anoté en el diario de ayer.', findRichText: true),
        findsOneWidget,
      );
      await p.tap(find.text('Enlazar'));
      await p.pumpAndSettle();
      expect(
        c.notaPorId('a')!.contenido,
        'Lo anoté en el [[Diario|diario]] de ayer.',
      );
      expect(
        find.text('Ninguna otra nota nombra a esta sin enlazarla.'),
        findsOneWidget,
      );
    });

    testWidgets('Tras [[Nota# se ofrecen sus secciones', (p) async {
      final c = await abrir(p, [
        nota('o', 'Origen', ''),
        nota('d', 'Destino', '# Inicio\n## **Plan**\n## Cierre'),
      ], modo: ModoEditor.editar);
      final editor = find.byKey(const Key('markdown-editor'));
      await p.tap(editor);
      await p.pumpAndSettle();
      await p.enterText(editor, 'Ver [[Destino#pl');
      await p.pumpAndSettle();
      final lista = find.byKey(const Key('sugerencias-editor'));
      expect(
        find.descendant(of: lista, matching: find.text('Plan')),
        findsOneWidget,
      );
      await p.sendKeyEvent(LogicalKeyboardKey.enter);
      await p.pumpAndSettle();
      expect(c.notaPorId('o')!.contenido, 'Ver [[Destino#Plan]]');
    });
  });

  test('Tras [[Nota# lo escrito es la sección', () {
    final disparo = Autocompletado.disparo(
      const TextEditingValue(
        text: 'a [[Nota#pl',
        selection: TextSelection.collapsed(offset: 11),
      ),
    )!;
    final seccion = Autocompletado.seccion(disparo)!;
    expect(seccion.nota, 'Nota');
    expect(seccion.disparo.tipo, TipoSugerencia.seccion);
    expect(seccion.disparo.inicio, 'a [[Nota#'.length);
    expect(seccion.disparo.consulta, 'pl');
    expect(Autocompletado.textoSeccion('**Plan** `x`'), 'Plan x');
  });
}
