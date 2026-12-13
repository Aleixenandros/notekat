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
import 'package:notekat/interfaz/componentes/inspector_nota.dart';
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

    test('Una sección subrayada se encuentra y acaba en la siguiente', () {
      final n = nota(
        'n',
        'N',
        'Inicio\n======\nuno\n\nTema\n----\ndos\n\n---\n\n### Detalle\ntres\n\n'
            'Otro tema\n---------\ncuatro\n',
      );
      expect(DestinoEnlace.encabezado(n, 'tema')?.level, 2);
      expect(
        DestinoEnlace.textoSeccion(n, 'Tema'),
        'Tema\n----\ndos\n\n---\n\n### Detalle\ntres',
      );
      expect(
        DestinoEnlace.textoSeccion(n, 'otro tema'),
        'Otro tema\n---------\ncuatro',
      );
      expect(DestinoEnlace.textoSeccion(n, 'Inicio'), n.contenido.trimRight());
      // El texto bajo una línea divisoria no es una sección.
      expect(DestinoEnlace.encabezado(n, 'dos'), isNull);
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

  group('Renombrar con títulos que llevan «#»', () {
    bool Function(String) hay(Iterable<String> titulos) {
      final claves = {for (final titulo in titulos) titulo.toLowerCase()};
      return (titulo) => claves.contains(titulo.toLowerCase());
    }

    String renombrar(
      String fuente,
      Map<String, String> cambios,
      List<String> titulos,
    ) => SintaxisEnlaceInterno.renombrarDestinos(
      fuente,
      cambios,
      existe: hay(titulos),
    );

    test('Con la nota «Plan#Hoy», el enlace es suyo y no cambia', () {
      expect(
        renombrar(
          '[[Plan#Hoy|Lista]], [[plan#hoy]], [[Plan#Mañana]] y [[Plan]]',
          {'Plan': 'Agenda'},
          ['Plan', 'Plan#Hoy'],
        ),
        '[[Plan#Hoy|Lista]], [[plan#hoy]], [[Agenda#Mañana]] y [[Agenda]]',
      );
      // Si la que cambia es ella, el enlace la sigue.
      expect(
        renombrar(
          '[[Plan#Hoy|Lista]], [[Plan#Hoy#Tarde]] y [[Plan]]',
          {'Plan#Hoy': 'Hoy'},
          ['Plan', 'Plan#Hoy'],
        ),
        '[[Hoy|Lista]], [[Hoy#Tarde]] y [[Plan]]',
      );
    });

    test('Sin ella, es una sección de «Plan» y sigue al título', () {
      expect(
        renombrar(
          '[[Plan#Hoy|Lista]] y [[ plan # Hoy ]]',
          {'Plan': 'Agenda'},
          ['Plan'],
        ),
        '[[Agenda#Hoy|Lista]] y [[Agenda#Hoy]]',
      );
    });

    test('«C» y «C#» no se confunden', () {
      const fuente = '[[C]], [[C#]], [[C#|do]], [[C#Clases]] y [[C##Clases|x]]';
      expect(
        renombrar(fuente, {'C': 'Lenguaje C'}, ['C', 'C#']),
        '[[Lenguaje C]], [[C#]], [[C#|do]], [[Lenguaje C#Clases]] '
        'y [[C##Clases|x]]',
      );
      expect(
        renombrar(fuente, {'C#': 'CSharp'}, ['C', 'C#']),
        '[[C]], [[CSharp]], [[CSharp|do]], [[C#Clases]] y [[CSharp#Clases|x]]',
      );
      // Solo con «C#», lo que sigue al primer «#» no es una sección de «C».
      expect(
        renombrar(
          '[[C#]], [[C#Clases]] y [[C##Clases]]',
          {'C#': 'CSharp'},
          ['C#'],
        ),
        '[[CSharp]], [[C#Clases]] y [[CSharp#Clases]]',
      );
    });

    test('Con varios «#» manda el título más largo que exista', () {
      const fuente = '[[A#B#C]], [[A#B]], [[A#X#Y|alias]] y [[A]]';
      expect(
        renombrar(fuente, {'A': 'Z'}, ['A', 'A#B']),
        '[[A#B#C]], [[A#B]], [[Z#X#Y|alias]] y [[Z]]',
      );
      expect(
        renombrar(fuente, {'A#B': 'Z'}, ['A', 'A#B']),
        '[[Z#C]], [[Z]], [[A#X#Y|alias]] y [[A]]',
      );
      expect(
        renombrar(fuente, {'A': 'Z'}, ['A']),
        '[[Z#B#C]], [[Z#B]], [[Z#X#Y|alias]] y [[Z]]',
      );
    });

    test(
      'Las secciones propias y el código se quedan; la incrustada sigue',
      () {
        expect(
          renombrar(
            '[[#Hoy]], `[[Plan#Hoy]]`, ![[Plan#Hoy]]\n'
            '```\n[[Plan]]\n```\n',
            {'Plan': 'Agenda'},
            ['Plan', 'Hoy'],
          ),
          '[[#Hoy]], `[[Plan#Hoy]]`, ![[Agenda#Hoy]]\n'
          '```\n[[Plan]]\n```\n',
        );
        // Una nota puede llamarse «#Hoy»: entonces el enlace es suyo.
        expect(
          renombrar('[[#Hoy]] y [[#Hoy#Tarde|t]]', {'#Hoy': 'Hoy'}, ['#Hoy']),
          '[[Hoy]] y [[Hoy#Tarde|t]]',
        );
      },
    );

    test('Cada enlace lleva a la misma nota antes y después', () {
      const titulos = ['Plan', 'Plan#Hoy', 'C', 'C#', 'A', 'A#B', 'Origen'];
      const fuente =
          '[[Plan]] [[Plan#Hoy|Lista]] [[plan#Mañana]] ![[Plan#Hoy#Tarde]] '
          '[[C]] [[C#]] [[C#Clases]] [[C##Clases|x]] [[A#B#C]] [[A#B]] '
          '[[A#X#Y]] [[A]] [[#Hoy]] [[Nada#Hoy]]';
      const cambios = <Map<String, String>>[
        {'Plan': 'Agenda'},
        {'Plan#Hoy': 'Hoy'},
        {'C': 'Lenguaje C'},
        {'C#': 'CSharp'},
        {'A': 'Z'},
        {'A#B': 'Z'},
        // Encadenados e intercambiados: se cambian a la vez.
        {'Plan#Hoy': 'Hoy', 'Plan': 'Plan#Hoy'},
        {'A': 'A#B', 'A#B': 'A'},
        {'C': 'C#', 'C#': 'C##'},
      ];
      List<(String?, String?)> destinos(String texto, Map<String, Nota> notas) {
        Nota? buscar(String titulo) => notas[titulo.toLowerCase()];
        return [
          for (final enlace in RegExp(r'\[\[([^\]|]+)').allMatches(texto))
            switch (DestinoEnlace.resolver(
              enlace[1]!,
              buscar,
              origen: notas.values.firstWhere((n) => n.id == 'Origen'),
            )) {
              null => (null, null),
              final resuelto => (resuelto.nota.id, resuelto.seccion),
            },
        ];
      }

      for (final cambio in cambios) {
        // El identificador de cada nota es su título de antes.
        final antes = {
          for (final titulo in titulos)
            titulo.toLowerCase(): nota(titulo, titulo, ''),
        };
        final despues = {
          for (final titulo in titulos)
            (cambio[titulo] ?? titulo).toLowerCase(): nota(
              titulo,
              cambio[titulo] ?? titulo,
              '',
            ),
        };
        final renombrada = renombrar(fuente, cambio, titulos);
        expect(
          destinos(renombrada, despues),
          destinos(fuente, antes),
          reason: '$cambio → $renombrada',
        );
        // Da igual que se pregunte por los títulos de antes o por los de
        // después: los que cambian se cuentan aparte.
        expect(
          SintaxisEnlaceInterno.renombrarDestinos(
            fuente,
            cambio,
            existe: hay(despues.keys),
          ),
          renombrada,
          reason: '$cambio',
        );
      }
    });

    test('Si otra nota se quedaría con el enlace, no se toca', () {
      // «Agenda#Hoy» ya existe: `[[Agenda#Hoy]]` sería suyo, no la sección.
      expect(
        renombrar(
          '[[Plan#Hoy|Lista]] y [[Plan]]',
          {'Plan': 'Agenda'},
          ['Plan', 'Agenda#Hoy'],
        ),
        '[[Plan#Hoy|Lista]] y [[Agenda]]',
      );
    });

    test('La lectura que vale es la primera cuya nota existe', () {
      final existe = hay(['Plan', 'Plan#Hoy', 'C#']);
      expect(DestinoEnlace.lectura('Plan#Hoy', existe), (
        nota: 'Plan#Hoy',
        seccion: null,
      ));
      expect(DestinoEnlace.lectura('Plan#Hoy#Tarde', existe), (
        nota: 'Plan#Hoy',
        seccion: 'Tarde',
      ));
      expect(DestinoEnlace.lectura('plan#Mañana', existe), (
        nota: 'plan',
        seccion: 'Mañana',
      ));
      expect(DestinoEnlace.lectura('C#', existe), (nota: 'C#', seccion: null));
      expect(DestinoEnlace.lectura('#Hoy', existe), (nota: '', seccion: 'Hoy'));
      expect(DestinoEnlace.lectura('Nada#Hoy', existe), isNull);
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

    test('Un enlace a una sección subrayada devuelve dónde empieza', () async {
      const origen = '[[Plan#Tema]] y [[#Aquí]]\n\nAquí\n====\nFin';
      const plan = 'Inicio\n======\n\nIntro\n\n---\n\nTema\n----\nAlgo';
      final c = await controlador([
        nota('o', 'Origen', origen),
        nota('d', 'Plan', plan),
      ]);
      expect(
        c.abrirEnlaceInterno('#aquí', origen: c.notaPorId('o')),
        origen.indexOf('Aquí\n'),
      );
      expect(c.notaSeleccionada!.id, 'o');
      expect(
        c.abrirEnlaceInterno('Plan#Tema', origen: c.notaPorId('o')),
        plan.indexOf('Tema'),
      );
      expect(c.notaSeleccionada!.id, 'd');
      expect(c.abrirEnlaceInterno('Plan#Intro'), isNull);
    });

    test('Renombrar una nota cambia los enlaces a sus secciones', () async {
      final c = await controlador([
        nota('d', 'Destino', '# Plan'),
        nota('o', 'Origen', '[[Destino#Plan]] y [[Destino]]'),
      ]);
      expect(c.renombrarNota('d', 'Meta'), isNull);
      expect(c.notaPorId('o')!.contenido, '[[Meta#Plan]] y [[Meta]]');
    });

    test('Renombrar «Plan» no toca el enlace a la nota «Plan#Hoy»', () async {
      final c = await controlador([
        nota('p', 'Plan', '# Hoy\n# Mañana'),
        nota('h', 'Plan#Hoy', 'Otra nota'),
        nota('l', 'Lista', '[[Plan#Hoy|Lista]] y ![[Plan#Mañana]]'),
      ]);
      Nota lista() => c.notaPorId('l')!;
      String? destino(String enlace) =>
          c.resolverEnlace(enlace, origen: lista())?.nota.id;
      expect(destino('Plan#Hoy'), 'h');
      expect(destino('Plan#Mañana'), 'p');

      expect(c.renombrarNota('p', 'Agenda'), isNull);
      expect(lista().contenido, '[[Plan#Hoy|Lista]] y ![[Agenda#Mañana]]');
      expect(destino('Plan#Hoy'), 'h');
      expect(destino('Agenda#Mañana'), 'p');
      expect(c.enlacesEntrantes(c.notaPorId('h')!).map((n) => n.id), ['l']);

      // Al renombrar la otra, el enlace la sigue y conserva el alias.
      expect(c.renombrarNota('h', 'Hoy'), isNull);
      expect(lista().contenido, '[[Hoy|Lista]] y ![[Agenda#Mañana]]');
      expect(destino('Hoy'), 'h');
    });

    test(
      'Sin la nota «Plan#Hoy», el enlace sigue a «Plan» con su sección',
      () async {
        final c = await controlador([
          nota('p', 'Plan', '# Hoy'),
          nota('l', 'Lista', '[[Plan#Hoy|Lista]]'),
        ]);
        expect(c.renombrarNota('p', 'Agenda'), isNull);
        final lista = c.notaPorId('l')!;
        expect(lista.contenido, '[[Agenda#Hoy|Lista]]');
        final resuelto = c.resolverEnlace('Agenda#Hoy', origen: lista)!;
        expect((resuelto.nota.id, resuelto.seccion), ('p', 'Hoy'));
      },
    );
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

    testWidgets('Una sección subrayada se incrusta hasta la siguiente', (
      p,
    ) async {
      await abrir(p, [
        nota('o', 'Origen', '![[Plan#Tema]]\n\n![[Plan#Código]]'),
        nota(
          'd',
          'Plan',
          'Inicio\n======\nFuera\n\nTema\n----\nDentro del tema\n\n'
              'Otro\n----\nAparte\n\n```\nCódigo\n------\n```\n',
        ),
      ]);
      expect(enMarco('Dentro del tema'), findsOneWidget);
      expect(enMarco('Fuera'), findsNothing);
      expect(enMarco('Aparte'), findsNothing);
      // Lo subrayado dentro de un bloque de código no es una sección.
      expect(
        find.text('No hay ninguna sección «Código» en esta nota.'),
        findsOneWidget,
      );
    });

    testWidgets('El índice de los detalles lleva a un título subrayado', (
      p,
    ) async {
      const contenido =
          'Inicio\n======\n\nTexto\n\n---\n\nTema\n----\nAlgo\n\n'
          '```\nCódigo\n------\n```\n';
      await abrir(p, [nota('d', 'Plan', contenido)], modo: ModoEditor.editar);
      if (find.text('ENLACES ENTRANTES').evaluate().isEmpty) {
        await p.tap(find.byTooltip('Mostrar detalles'));
        await p.pumpAndSettle();
      }
      expect(find.text('Inicio'), findsOneWidget);
      expect(find.text('Código'), findsNothing);
      await p.tap(find.text('Tema'));
      await p.pumpAndSettle();
      final campo = p.widget<EditableText>(
        find.descendant(
          of: find.byKey(const Key('markdown-editor')),
          matching: find.byType(EditableText),
        ),
      );
      expect(campo.controller.selection.baseOffset, contenido.indexOf('Tema'));
    });

    testWidgets('Una cabecera YAML se lee como código y no sale en el índice', (
      p,
    ) async {
      await abrir(p, [
        nota(
          'd',
          'Plan',
          '---\ntitle: Plan\ntags: [a, b]\n---\n\nTema\n====\n',
        ),
      ]);
      final bloque = p.widget<BloqueCodigo>(find.byType(BloqueCodigo));
      expect(bloque.codigo, 'title: Plan\ntags: [a, b]');
      expect(bloque.lenguaje, 'yaml');
      if (find.text('ENLACES ENTRANTES').evaluate().isEmpty) {
        await p.tap(find.byTooltip('Mostrar detalles'));
        await p.pumpAndSettle();
      }
      // En el índice, solo el título de verdad.
      Finder enDetalles(String texto) => find.descendant(
        of: find.byType(InspectorNota),
        matching: find.textContaining(texto),
      );
      expect(enDetalles('Tema'), findsOneWidget);
      expect(enDetalles('title'), findsNothing);
      expect(enDetalles('tags'), findsNothing);
    });

    testWidgets('Tras [[Nota# se ofrecen también los títulos subrayados', (
      p,
    ) async {
      final c = await abrir(p, [
        nota('o', 'Origen', ''),
        nota('d', 'Plan', 'Inicio\n======\n\n---\n\n**Tema**\n----\nAlgo'),
      ], modo: ModoEditor.editar);
      final editor = find.byKey(const Key('markdown-editor'));
      await p.tap(editor);
      await p.pumpAndSettle();
      await p.enterText(editor, 'Ver [[Plan#te');
      await p.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const Key('sugerencias-editor')),
          matching: find.text('Tema'),
        ),
        findsOneWidget,
      );
      await p.sendKeyEvent(LogicalKeyboardKey.enter);
      await p.pumpAndSettle();
      expect(c.notaPorId('o')!.contenido, 'Ver [[Plan#Tema]]');
    });

    testWidgets(
      'Un enlace a un título subrayado lleva hasta él en la lectura',
      (p) async {
        final relleno = List.generate(80, (i) => 'Párrafo $i.').join('\n\n');
        final c = await abrir(p, [
          nota('o', 'Origen', '[[Plan#Tema]]'),
          nota('d', 'Plan', '$relleno\n\nTema\n----\n\nAquí.\n\n$relleno'),
        ]);
        final lectura = find.byType(CuerpoLectura);
        await p.tap(
          find.descendant(
            of: lectura,
            matching: find.text('Plan#Tema', findRichText: true),
          ),
        );
        await p.pumpAndSettle();
        expect(c.notaSeleccionada!.id, 'd');
        final tema = find.descendant(
          of: lectura,
          matching: find.text('Tema', findRichText: true),
        );
        final alto = p.view.physicalSize.height;
        expect(p.getTopLeft(tema).dy, inInclusiveRange(0, alto / 2));
      },
    );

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
