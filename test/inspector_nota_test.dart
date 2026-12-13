// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/dominio/boveda.dart';
import 'package:notekat/dominio/destino_enlace.dart';
import 'package:notekat/dominio/menciones_recordadas.dart';
import 'package:notekat/dominio/nota.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';
import 'package:notekat/interfaz/componentes/inspector_nota.dart';
import 'package:notekat/interfaz/tema_aplicacion.dart';

import 'soporte/repositorio_memoria.dart';

Nota nota(String id, String titulo, String contenido) => Nota(
  id: id,
  titulo: titulo,
  contenido: contenido,
  creadaEl: DateTime(2026),
  modificadaEl: DateTime(2026),
);

Future<ControladorBoveda> controlador(List<Nota> notas) async {
  final c = ControladorBoveda(
    RepositorioMemoria()
      ..guardada = Boveda(notas: notas, idSeleccionada: notas.first.id),
  );
  await c.inicializar();
  addTearDown(c.dispose);
  return c;
}

/// Los detalles de la nota abierta, solos. Con [escuchar] se rehacen con cada
/// aviso del controlador, como en la columna de escritorio; sin él nadie los
/// reconstruye, como en la hoja del móvil.
Future<void> montar(
  WidgetTester p,
  ControladorBoveda c, {
  List<int> Function(String fuente, String titulo) buscar =
      MencionesSinEnlazar.buscar,
  bool escuchar = true,
  void Function(String nota, int offset)? alMencion,
}) async {
  p.view.devicePixelRatio = 1;
  p.view.physicalSize = const Size(360, 800);
  addTearDown(p.view.reset);
  GestorIdiomas.instancia.actual = 'es';
  Widget detalles(BuildContext context) {
    final abierta = c.notaSeleccionada;
    if (abierta == null) return const SizedBox();
    return InspectorNota(
      controller: c,
      nota: abierta,
      alEncabezado: (_) {},
      alMencion: alMencion,
      buscarMenciones: buscar,
    );
  }

  await p.pumpWidget(
    MaterialApp(
      theme: TemaAplicacion.build(Brightness.light),
      home: Scaffold(
        body: escuchar
            ? ListenableBuilder(
                listenable: c,
                builder: (context, _) => detalles(context),
              )
            : Builder(builder: detalles),
      ),
    ),
  );
  await p.pumpAndSettle();
}

const indice = Key('en-esta-nota');
const entrantes = Key('enlaces-entrantes');
const menciones = Key('menciones-sin-enlazar');

/// Lo que dice la cabecera de un apartado: su título y, si lo hay, su recuento.
List<String> cabecera(WidgetTester p, Key apartado) => [
  for (final texto in p.widgetList<Text>(
    find.descendant(of: find.byKey(apartado), matching: find.byType(Text)),
  ))
    texto.data!,
];

/// El recuadro de la nota [titulo] en los enlaces entrantes o en las menciones.
Finder recuadro(String titulo) => find.descendant(
  of: find.byType(InspectorNota),
  matching: find.ancestor(
    of: find.text(titulo),
    matching: find.byType(DecoratedBox),
  ),
);

/// Desplaza los detalles hasta que [destino] queda a la vista.
Future<void> irA(WidgetTester p, Finder destino, {bool arriba = false}) async {
  await p.scrollUntilVisible(destino, arriba ? -300 : 300);
  await p.pumpAndSettle();
}

Finder boton(String texto, {Finder? en}) {
  final botones = find.widgetWithText(TextButton, texto);
  return en == null ? botones : find.descendant(of: en, matching: botones);
}

/// Si el foco del teclado está en [donde] o en algo que contiene.
bool enfocado(Finder donde) {
  final foco = FocusManager.instance.primaryFocus;
  bool suyo(Widget w) => w is Focus && w.focusNode == foco;
  return donde.evaluate().isNotEmpty &&
      find
          .descendant(
            of: donde,
            matching: find.byWidgetPredicate(suyo),
            matchRoot: true,
          )
          .evaluate()
          .isNotEmpty;
}

/// Pulsa el tabulador hasta que el foco llega a [destino].
Future<void> tabularHasta(
  WidgetTester p,
  Finder destino, {
  bool atras = false,
}) async {
  for (var i = 0; i < 400 && !enfocado(destino); i++) {
    if (atras) await p.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await p.sendKeyEvent(LogicalKeyboardKey.tab);
    if (atras) await p.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await p.pump();
  }
  expect(enfocado(destino), isTrue, reason: 'No se llega con el tabulador.');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GestorIdiomas.instancia.cargar());

  group('Menciones recordadas', () {
    late List<String> leidos;
    List<int> contar(String fuente, String titulo) {
      leidos.add(fuente);
      return MencionesSinEnlazar.buscar(fuente, titulo);
    }

    setUp(() => leidos = []);

    test(
      'Cada texto se lee una vez mientras no cambien ni él ni el título',
      () {
        final recordadas = MencionesRecordadas(contar);
        var notas = [
          nota('a', 'A', 'Habla del plan.'),
          nota('b', 'B', 'Nada.'),
          nota('c', 'C', 'El Plan, otra vez: plan.'),
        ];
        final primera = recordadas.entre(notas, 'Plan');
        expect(primera.completo, isTrue);
        expect(
          [for (final hallada in primera.notas) hallada.nota.id],
          ['a', 'c'],
        );
        expect(primera.notas.last.posiciones, [3, 19]);
        expect(leidos, hasLength(3));

        // Otra vez, con las mismas notas y con copias que dicen lo mismo.
        recordadas.entre(notas, 'Plan');
        recordadas.entre([
          for (final una in notas) una.copiar(favorita: true),
        ], 'Plan');
        expect(leidos, hasLength(3));

        // Cambia el texto de una: solo se lee ese.
        notas = [
          notas[0],
          notas[1].copiar(contenido: 'Ahora sí: plan.'),
          notas[2],
        ];
        final segunda = recordadas.entre(notas, 'Plan');
        expect(leidos.skip(3), ['Ahora sí: plan.']);
        expect(
          [for (final hallada in segunda.notas) hallada.nota.id],
          ['a', 'b', 'c'],
        );

        // Una nota que se va y vuelve se lee de nuevo: de las que no están no
        // se guarda nada.
        recordadas.entre(notas.take(2), 'Plan');
        expect(leidos, hasLength(4));
        recordadas.entre(notas, 'Plan');
        expect(leidos.skip(4), [notas[2].contenido]);

        // Con otro título lo recordado no vale.
        expect(recordadas.entre(notas, 'Ahora').notas.single.nota.id, 'b');
        expect(leidos, hasLength(8));
      },
    );

    test('Lo que no cabe en una tanda queda para la siguiente', () {
      final recordadas = MencionesRecordadas(contar);
      // Cien letras cada una.
      final notas = [
        for (var i = 0; i < 10; i++) nota('n$i', 'N$i', 'plan ${'x' * 95}'),
      ];
      var hallazgo = recordadas.entre(notas, 'Plan', tanda: 250);
      expect(hallazgo.completo, isFalse);
      expect(
        [for (final hallada in hallazgo.notas) hallada.nota.id],
        ['n0', 'n1', 'n2'],
      );
      var tandas = 1;
      while (!hallazgo.completo) {
        hallazgo = recordadas.entre(notas, 'Plan', tanda: 250);
        tandas++;
      }
      expect(tandas, 4);
      expect(hallazgo.notas, hasLength(10));
      expect(leidos, hasLength(10));

      // Ni las notas vacías ni una tanda nula la dejan sin acabar.
      final vacias = [for (var i = 0; i < 3; i++) nota('v$i', 'V$i', '')];
      final otras = MencionesRecordadas(contar);
      expect(otras.entre(vacias, 'Plan', tanda: 0).completo, isFalse);
      expect(otras.entre(vacias, 'Plan', tanda: 0).completo, isFalse);
      expect(otras.entre(vacias, 'Plan', tanda: 0).completo, isTrue);
    });

    test('Lo de una sola nota también se recuerda', () {
      final recordadas = MencionesRecordadas(contar);
      final una = nota('a', 'A', 'El plan y el plan.');
      expect(recordadas.de(una, 'Plan'), [3, 13]);
      expect(recordadas.de(una.copiar(carpeta: 'Otra'), 'Plan'), [3, 13]);
      expect(leidos, hasLength(1));
      expect(recordadas.de(una.copiar(contenido: 'Nada.'), 'Plan'), isEmpty);
      expect(recordadas.de(una, 'El'), isEmpty);
      expect(leidos, hasLength(3));
    });
  });

  group('Los detalles no releen las notas al reconstruirse', () {
    // Las de la medición de la auditoría: 999 notas de 50 líneas y «Destino».
    final texto = List.filled(
      50,
      'Texto con palabras y un [[enlace]].',
    ).join('\n');
    List<Nota> boveda() => [
      nota('destino', 'Destino', 'Hola.'),
      for (var i = 0; i < 999; i++) nota('n$i', 'Nota $i', texto),
    ];

    testWidgets('Sin cambios no se recorre ningún texto; al editar, solo el '
        'de la nota editada', (p) async {
      final c = await controlador(boveda());
      var recorridos = 0;
      String? ultimo;
      List<int> contar(String fuente, String titulo) {
        recorridos++;
        ultimo = fuente;
        return MencionesSinEnlazar.buscar(fuente, titulo);
      }

      await montar(p, c, buscar: contar);
      expect(recorridos, 0, reason: 'Plegado no se busca nada.');
      await p.tap(find.byKey(menciones));
      await p.pumpAndSettle();
      expect(recorridos, 999);
      expect(
        find.text('Ninguna otra nota nombra a esta sin enlazarla.'),
        findsOneWidget,
      );

      // Reconstruir sin que cambie ninguna nota.
      for (var i = 0; i < 5; i++) {
        c.configurar('prueba', i);
        await p.pumpAndSettle();
      }
      expect(recorridos, 999);

      // Lo que no toca el texto tampoco obliga a releerlo.
      c.alternarFavorita('n7');
      await p.pumpAndSettle();
      expect(recorridos, 999);

      // Una edición solo invalida lo de esa nota.
      final editado = '$texto\nAquí se nombra el destino.';
      c.actualizarContenido('n500', editado);
      await p.pumpAndSettle();
      expect(recorridos, 1000);
      expect(ultimo, editado);
      expect(find.text('Nota 500'), findsOneWidget);

      // Una nota nueva se lee; llevar otra a la papelera no lee nada.
      c.crearNota(titulo: 'Nueva', contenido: 'Recién creada.');
      c.seleccionarNota('destino');
      await p.pumpAndSettle();
      expect(recorridos, 1001);
      expect(ultimo, 'Recién creada.');
      c.enviarPapelera('n3');
      await p.pumpAndSettle();
      expect(recorridos, 1001);

      // Con otro título lo recordado ya no vale: se leen las 999 que quedan.
      expect(c.renombrarNota('destino', 'Palabras'), isNull);
      await p.pumpAndSettle();
      expect(recorridos, 2000);
      expect(find.text('Nota 0'), findsOneWidget);
      expect(p.takeException(), isNull);
    });

    testWidgets('Mientras quedan notas por leer, el recuento se da por '
        'parcial', (p) async {
      // Tres notas llenan una tanda: las ocho necesitan tres.
      final relleno = 'x' * (MencionesRecordadas.tandaHabitual ~/ 3);
      final c = await controlador([
        nota('destino', 'Destino', ''),
        for (var i = 0; i < 8; i++) nota('n$i', 'Nota $i', 'Destino. $relleno'),
      ]);
      final semantica = p.ensureSemantics();
      await montar(p, c);
      expect(cabecera(p, menciones), ['MENCIONES SIN ENLAZAR']);
      await p.tap(find.byKey(menciones));
      await p.pump();
      expect(cabecera(p, menciones), ['MENCIONES SIN ENLAZAR', '3+']);
      expect(
        p.getSemantics(find.byKey(menciones)),
        containsSemantics(
          label: 'MENCIONES SIN ENLAZAR\nNotas encontradas por ahora: 3',
        ),
      );
      expect(find.text('Buscando en el resto de las notas…'), findsOneWidget);
      await p.pump();
      expect(cabecera(p, menciones).last, '6+');
      await p.pumpAndSettle();
      expect(cabecera(p, menciones).last, '8');
      expect(
        p.getSemantics(find.byKey(menciones)),
        containsSemantics(label: 'MENCIONES SIN ENLAZAR\nNotas: 8'),
      );
      expect(find.text('Buscando en el resto de las notas…'), findsNothing);
      semantica.dispose();
    });
  });

  group('Detalles de una nota muy enlazada', () {
    testWidgets('Índice, enlaces entrantes y menciones se pliegan y dicen '
        'cuánto tienen', (p) async {
      final c = await controlador([
        nota('d', 'Destino', '# Uno\n\n## Dos\n\nTexto.'),
        nota('a', 'Alfa', 'Mira [[Destino]].'),
        nota('b', 'Beta', 'Y [[Destino|aquí]]. El destino se nombra.'),
        nota('g', 'Gamma', 'Solo nombra el destino.'),
      ]);
      final semantica = p.ensureSemantics();
      await montar(p, c);
      expect(cabecera(p, indice), ['EN ESTA NOTA', '2']);
      expect(cabecera(p, entrantes), ['ENLACES ENTRANTES', '2']);
      // Plegadas no se buscan, así que no hay nada que contar.
      expect(cabecera(p, menciones), ['MENCIONES SIN ENLAZAR']);
      expect(
        p.getSemantics(find.byKey(indice)),
        containsSemantics(
          label: 'EN ESTA NOTA\nEncabezados: 2',
          isButton: true,
          hasExpandedState: true,
          isExpanded: true,
          hasTapAction: true,
          isFocusable: true,
        ),
      );
      expect(
        p.getSemantics(find.byKey(entrantes)),
        containsSemantics(label: 'ENLACES ENTRANTES\nNotas: 2'),
      );
      expect(
        p.getSemantics(find.byKey(menciones)),
        containsSemantics(hasExpandedState: true, isExpanded: false),
      );

      await p.tap(find.byKey(indice));
      await p.pumpAndSettle();
      expect(find.text('Uno'), findsNothing);
      expect(find.text('Dos'), findsNothing);
      expect(cabecera(p, indice), ['EN ESTA NOTA', '2']);
      expect(
        p.getSemantics(find.byKey(indice)),
        containsSemantics(hasExpandedState: true, isExpanded: false),
      );

      expect(find.text('Alfa'), findsOneWidget);
      await p.tap(find.byKey(entrantes));
      await p.pumpAndSettle();
      expect(find.text('Alfa'), findsNothing);
      expect(find.text('Beta'), findsNothing);
      expect(cabecera(p, entrantes), ['ENLACES ENTRANTES', '2']);

      await p.tap(find.byKey(menciones));
      await p.pumpAndSettle();
      expect(cabecera(p, menciones), ['MENCIONES SIN ENLAZAR', '2']);
      expect(find.text('Beta'), findsOneWidget);
      expect(find.text('Gamma'), findsOneWidget);
      expect(find.text('Alfa'), findsNothing);

      // Y vuelven a desplegarse.
      await p.tap(find.byKey(indice));
      await p.pumpAndSettle();
      expect(find.text('Uno'), findsOneWidget);
      expect(p.takeException(), isNull);
      semantica.dispose();
    });

    testWidgets('Cada espacio recuerda sus apartados abiertos, también al '
        'volver a abrir la bóveda', (p) async {
      const vacio = 'Ninguna otra nota nombra a esta sin enlazarla.';
      final repositorio = RepositorioMemoria()
        ..guardada = Boveda(
          notas: [
            nota('a', 'Alfa', '# Uno\n\nTexto.'),
            nota('b', 'Beta', 'Mira [[Alfa]].'),
          ],
          idSeleccionada: 'a',
        );
      final c = ControladorBoveda(repositorio);
      await c.inicializar();
      addTearDown(c.dispose);
      await montar(p, c);
      // De fábrica: índice y enlaces a la vista, menciones plegadas.
      expect(find.text('Uno'), findsOneWidget);
      expect(find.text('Beta'), findsOneWidget);
      expect(find.text(vacio), findsNothing);
      expect(c.preferencias.containsKey('detalles_abiertos'), isFalse);

      await p.tap(find.byKey(indice));
      await p.pumpAndSettle();
      await p.tap(find.byKey(menciones));
      await p.pumpAndSettle();
      expect(find.text('Uno'), findsNothing);
      expect(find.text(vacio), findsOneWidget);
      expect(c.preferencias['detalles_abiertos'], ['entrantes', 'menciones']);

      // Otro espacio empieza como de fábrica y guarda lo suyo.
      expect(c.crearEspacio('Trabajo'), isNull);
      final trabajo = c.espacioActivo;
      final gamma = c.crearNota(titulo: 'Gamma', contenido: '# Dos').id;
      await p.pumpAndSettle();
      expect(find.text('Dos'), findsOneWidget);
      expect(find.text(vacio), findsNothing);
      await p.tap(find.byKey(indice));
      await p.pumpAndSettle();
      expect(find.text('Dos'), findsNothing);
      expect(c.preferencias['detalles_abiertos_$trabajo'], ['entrantes']);
      expect(c.preferencias['detalles_abiertos'], ['entrantes', 'menciones']);

      // Al volver, cada uno está como se dejó.
      c.cambiarEspacio('');
      await p.pumpAndSettle();
      expect(c.notaSeleccionada!.id, 'a');
      expect(find.text('Uno'), findsNothing);
      expect(find.text('Beta'), findsOneWidget);
      expect(find.text(vacio), findsOneWidget);

      // También en la sesión siguiente.
      await c.guardarPendientes();
      final otra = ControladorBoveda(repositorio);
      await otra.inicializar();
      addTearDown(otra.dispose);
      await montar(p, otra);
      expect(otra.notaSeleccionada!.id, 'a');
      expect(find.text('Uno'), findsNothing);
      expect(find.text(vacio), findsOneWidget);
      otra.cambiarEspacio(trabajo);
      otra.seleccionarNota(gamma);
      await p.pumpAndSettle();
      expect(cabecera(p, indice), ['EN ESTA NOTA', '1']);
      expect(find.text('Dos'), findsNothing);
      expect(find.text(vacio), findsNothing);

      // Con el espacio se va lo que recordaba.
      otra.eliminarEspacio(trabajo, conservar: false);
      await p.pumpAndSettle();
      expect(
        otra.preferencias.containsKey('detalles_abiertos_$trabajo'),
        isFalse,
      );
      expect(otra.preferencias['detalles_abiertos'], [
        'entrantes',
        'menciones',
      ]);
      expect(p.takeException(), isNull);
    });

    testWidgets('Con 25 notas que la nombran se llega a la última con el '
        'teclado, se enlaza y el foco sigue en la fila que toca', (p) async {
      String dos(int n) => '$n'.padLeft(2, '0');
      final c = await controlador([
        nota('destino', 'Destino', 'Hola.'),
        for (var i = 1; i <= 25; i++)
          nota('m${dos(i)}', 'Nota ${dos(i)}', 'La ${dos(i)} cita el destino.'),
      ]);
      await montar(p, c);
      Finder enlazar(int n) => boton('Enlazar', en: recuadro('Nota ${dos(n)}'));

      // Todo con el teclado, también desplegar el apartado.
      await tabularHasta(p, find.byKey(menciones));
      await p.sendKeyEvent(LogicalKeyboardKey.enter);
      await p.pumpAndSettle();
      expect(cabecera(p, menciones), ['MENCIONES SIN ENLAZAR', '25']);

      // De entrada hay veinte; el resto, tras «Ver más».
      await tabularHasta(p, boton('Ver 5 más'));
      expect(find.text('Nota 20'), findsOneWidget);
      expect(find.text('Nota 21'), findsNothing);
      await p.sendKeyEvent(LogicalKeyboardKey.enter);
      await p.pumpAndSettle();
      expect(boton('Ver 5 más'), findsNothing);
      // El foco pasa a la primera de las que aparecen.
      expect(enfocado(recuadro('Nota 21')), isTrue);

      // Hasta la última, y se enlaza su mención.
      await tabularHasta(p, enlazar(25));
      final visible = p.getRect(find.byType(InspectorNota));
      expect(visible.contains(p.getCenter(enlazar(25))), isTrue);
      await p.sendKeyEvent(LogicalKeyboardKey.enter);
      await p.pumpAndSettle();
      expect(
        c.notaPorId('m25')!.contenido,
        'La 25 cita el [[Destino|destino]].',
      );
      expect(find.text('Nota 25'), findsNothing);
      // Era la última: el foco queda en la anterior, y a la vista.
      expect(enfocado(enlazar(24)), isTrue);
      expect(visible.contains(p.getCenter(enlazar(24))), isTrue);

      // En medio, el foco se queda en la que ocupa su sitio.
      await tabularHasta(p, enlazar(22), atras: true);
      await p.sendKeyEvent(LogicalKeyboardKey.enter);
      await p.pumpAndSettle();
      expect(
        c.notaPorId('m22')!.contenido,
        'La 22 cita el [[Destino|destino]].',
      );
      expect(find.text('Nota 22'), findsNothing);
      expect(enfocado(enlazar(23)), isTrue);
      await irA(p, find.byKey(menciones), arriba: true);
      expect(cabecera(p, menciones), ['MENCIONES SIN ENLAZAR', '23']);
      expect(p.takeException(), isNull);
    });

    testWidgets('Al enlazar la única mención, el foco vuelve a la cabecera '
        'del apartado', (p) async {
      final c = await controlador([
        nota('destino', 'Destino', 'Hola.'),
        nota('a', 'Alfa', 'Cita el destino.'),
      ]);
      await montar(p, c);
      await p.tap(find.byKey(menciones));
      await p.pumpAndSettle();
      await tabularHasta(p, boton('Enlazar'));
      await p.sendKeyEvent(LogicalKeyboardKey.enter);
      await p.pumpAndSettle();
      expect(c.notaPorId('a')!.contenido, 'Cita el [[Destino|destino]].');
      expect(enfocado(find.byKey(menciones)), isTrue);
      // La nota pasa a los enlaces entrantes.
      expect(cabecera(p, entrantes).last, '1');
      expect(cabecera(p, menciones).last, '0');
    });

    testWidgets('«Ver más» enseña el resto de los extractos de una nota', (
      p,
    ) async {
      final abiertas = <(String, int)>[];
      final enlaces = [for (var i = 1; i <= 5; i++) 'Línea $i con [[Destino]].']
          .join('\n');
      final sueltas = [
        for (var i = 1; i <= 6; i++) 'Frase $i sobre el destino.',
      ].join('\n');
      final c = await controlador([
        nota('destino', 'Destino', 'Hola.'),
        nota('e', 'Enlaza', enlaces),
        nota('s', 'Nombra', sueltas),
      ]);
      await montar(p, c, alMencion: (id, offset) => abiertas.add((id, offset)));
      Finder frase(String texto) => find.text(texto, findRichText: true);
      Finder fila(String texto) =>
          find.ancestor(of: frase(texto), matching: find.byType(InkWell)).first;

      // Enlaces entrantes: tres de cinco.
      expect(frase('Línea 3 con Destino.'), findsOneWidget);
      expect(frase('Línea 4 con Destino.'), findsNothing);
      await tabularHasta(p, boton('Ver 2 más'));
      await p.sendKeyEvent(LogicalKeyboardKey.enter);
      await p.pumpAndSettle();
      expect(frase('Línea 5 con Destino.'), findsOneWidget);
      expect(boton('Ver 2 más'), findsNothing);
      // El foco pasa a la primera de las que aparecen, y abre su mención.
      expect(enfocado(fila('Línea 4 con Destino.')), isTrue);
      await p.sendKeyEvent(LogicalKeyboardKey.enter);
      await p.pumpAndSettle();
      expect(abiertas, [
        ('e', enlaces.indexOf('[[Destino]]', enlaces.indexOf('Línea 4'))),
      ]);

      // Menciones sin enlazar: tres de seis, cada una con su botón.
      await p.tap(find.byKey(menciones));
      await p.pumpAndSettle();
      expect(boton('Enlazar'), findsNWidgets(3));
      await p.ensureVisible(boton('Ver 3 más'));
      await p.tap(boton('Ver 3 más'));
      await p.pumpAndSettle();
      expect(boton('Enlazar'), findsNWidgets(6));
      expect(frase('Frase 6 sobre el destino.'), findsOneWidget);
      expect(boton('Ver 3 más'), findsNothing);

      // Con otra nota abierta se vuelve a lo de entrada.
      c.seleccionarNota('e');
      c.seleccionarNota('destino');
      await p.pumpAndSettle();
      expect(frase('Línea 4 con Destino.'), findsOneWidget);
      c.seleccionarNota('e');
      await p.pumpAndSettle();
      c.seleccionarNota('destino');
      await p.pumpAndSettle();
      expect(frase('Línea 4 con Destino.'), findsNothing);
      expect(boton('Ver 2 más'), findsOneWidget);
      expect(p.takeException(), isNull);
    });

    testWidgets('Más de veinte enlaces entrantes se enseñan de veinte en '
        'veinte', (p) async {
      String dos(int n) => '$n'.padLeft(2, '0');
      final c = await controlador([
        nota('destino', 'Destino', 'Hola.'),
        for (var i = 1; i <= 45; i++)
          nota('o${dos(i)}', 'Origen ${dos(i)}', 'Va a [[Destino]].'),
      ]);
      await montar(p, c);
      expect(cabecera(p, entrantes), ['ENLACES ENTRANTES', '45']);
      await irA(p, boton('Ver 20 más'));
      expect(find.text('Origen 20'), findsOneWidget);
      expect(find.text('Origen 21'), findsNothing);
      await p.tap(boton('Ver 20 más'));
      await p.pumpAndSettle();
      expect(find.text('Origen 21'), findsOneWidget);
      await irA(p, boton('Ver 5 más'));
      expect(find.text('Origen 40'), findsOneWidget);
      await p.tap(boton('Ver 5 más'));
      await p.pumpAndSettle();
      await irA(p, find.text('Origen 45'));
      expect(find.textContaining('Ver '), findsNothing);
      expect(p.takeException(), isNull);
    });

    testWidgets('Donde nadie más los reconstruye, enlazar y plegar se ven '
        'al momento', (p) async {
      final c = await controlador([
        nota('destino', 'Destino', '# Uno'),
        nota('a', 'Alfa', 'Cita el destino.'),
      ]);
      await montar(p, c, escuchar: false);
      await p.tap(find.byKey(menciones));
      await p.pumpAndSettle();
      await p.tap(boton('Enlazar'));
      await p.pumpAndSettle();
      expect(c.notaPorId('a')!.contenido, 'Cita el [[Destino|destino]].');
      expect(boton('Enlazar'), findsNothing);
      expect(cabecera(p, entrantes).last, '1');
      await p.tap(find.byKey(indice));
      await p.pumpAndSettle();
      expect(find.text('Uno'), findsNothing);
    });

    Future<ControladorBoveda> conBotones(WidgetTester p) async {
      final c = await controlador([
        nota('destino', 'Destino', 'Hola.'),
        nota('a', 'Alfa', List.filled(5, 'Cita el destino.').join('\n')),
        for (var i = 0; i < 24; i++) nota('n$i', 'Nota $i', 'Y el destino.'),
      ]);
      await montar(p, c);
      await p.tap(find.byKey(menciones));
      await p.pumpAndSettle();
      return c;
    }

    testWidgets('En pantallas táctiles, cabeceras y botones miden 48 de '
        'alto y dicen de qué son', (p) async {
      final semantica = p.ensureSemantics();
      await conBotones(p);
      for (final apartado in [indice, entrantes, menciones]) {
        expect(p.getSize(find.byKey(apartado)).height, 48);
      }
      expect(p.getSize(boton('Enlazar').first).height, 48);
      expect(p.getSize(boton('Ver 2 más')).height, 48);
      expect(find.bySemanticsLabel('Enlazar la mención de Alfa'), findsWidgets);
      expect(find.bySemanticsLabel('Ver 2 más de Alfa'), findsOneWidget);
      await irA(p, boton('Ver 5 más'));
      expect(p.getSize(boton('Ver 5 más')).height, 48);
      expect(
        find.bySemanticsLabel('Ver 5 más en MENCIONES SIN ENLAZAR'),
        findsOneWidget,
      );
      semantica.dispose();
    });

    testWidgets('Con ratón, cabeceras y botones son compactos', (p) async {
      await conBotones(p);
      for (final apartado in [indice, entrantes, menciones]) {
        expect(p.getSize(find.byKey(apartado)).height, lessThan(36));
      }
      expect(p.getSize(boton('Enlazar').first).height, lessThan(36));
      expect(p.getSize(boton('Ver 2 más')).height, lessThan(36));
    }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

    testWidgets('El foco de cada fila se pinta por encima de su fondo', (
      p,
    ) async {
      final c = await controlador([
        nota('destino', 'Destino', '# Uno\n\n#etiqueta'),
        nota('a', 'Alfa', 'Mira [[Destino]]. Cita el destino.'),
      ]);
      await montar(p, c);
      await p.tap(find.byKey(menciones));
      await p.pumpAndSettle();
      final filas = find.descendant(
        of: find.byType(InspectorNota),
        matching: find.byType(InkWell),
      );
      expect(filas.evaluate().length, greaterThan(6));
      for (final fila in filas.evaluate()) {
        // Entre la fila y el lienzo que la resalta no hay ningún fondo.
        var tapada = false;
        fila.visitAncestorElements((anterior) {
          final w = anterior.widget;
          if (w is Material) return false;
          tapada |=
              w is ColoredBox ||
              (w is DecoratedBox &&
                  w.decoration is BoxDecoration &&
                  (w.decoration as BoxDecoration).color != null);
          return true;
        });
        expect(tapada, isFalse, reason: '${fila.widget}');
      }
    });
  });
}
