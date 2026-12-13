// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/dominio/boveda.dart';
import 'package:notekat/dominio/espacio.dart';
import 'package:notekat/dominio/nota.dart';
import 'package:notekat/dominio/revision_enlaces.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';
import 'package:notekat/interfaz/componentes/inspector_nota.dart';
import 'package:notekat/interfaz/tema_aplicacion.dart';

import 'soporte/repositorio_memoria.dart';

Nota nota(
  String id,
  String titulo,
  String contenido, {
  String espacio = '',
  String carpeta = '',
  bool eliminada = false,
}) => Nota(
  id: id,
  titulo: titulo,
  contenido: contenido,
  creadaEl: DateTime(2026),
  modificadaEl: DateTime(2026),
  espacio: espacio,
  carpeta: carpeta,
  eliminada: eliminada,
);

Future<ControladorBoveda> controlador(List<Nota> notas) async {
  final c = ControladorBoveda(
    RepositorioMemoria()
      ..guardada = Boveda(
        notas: notas,
        espacios: const [Espacio(id: 'e', nombre: 'Otro')],
        idSeleccionada: notas.first.id,
      ),
  );
  await c.inicializar();
  addTearDown(c.dispose);
  return c;
}

/// Los detalles de la nota abierta, desde los que se abre la revisión.
Future<void> montar(
  WidgetTester p,
  ControladorBoveda c, {
  void Function(String nota, int offset)? alMencion,
  List<EnlaceEscrito> Function(String fuente) leer = RevisionEnlaces.enlacesDe,
  Size tamano = const Size(900, 900),
  double ancho = 300,
}) async {
  p.view.devicePixelRatio = 1;
  p.view.physicalSize = tamano;
  addTearDown(p.view.reset);
  GestorIdiomas.instancia.actual = 'es';
  await p.pumpWidget(
    MaterialApp(
      theme: TemaAplicacion.build(Brightness.light),
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: ancho,
            child: ListenableBuilder(
              listenable: c,
              builder: (context, _) {
                final abierta = c.notaSeleccionada;
                if (abierta == null) return const SizedBox();
                return InspectorNota(
                  controller: c,
                  nota: abierta,
                  alEncabezado: (_) {},
                  alMencion: alMencion,
                  leerEnlaces: leer,
                );
              },
            ),
          ),
        ),
      ),
    ),
  );
  await p.pumpAndSettle();
}

const acceso = Key('revisar-enlaces');
const dialogo = Key('dialogo-revision-enlaces');
const confirmacion = Key('confirmar-reparacion');
const deshacer = Key('revision-deshacer');

Finder enRevision(Finder buscado) =>
    find.descendant(of: find.byKey(dialogo), matching: buscado);

/// «Ir al origen» de cada enlace de la lista, en su orden.
Finder get alOrigen =>
    enRevision(find.widgetWithText(TextButton, 'Ir al origen'));

/// El botón de una sugerencia, por lo que se lee en él.
Finder sugerencia(String rotulo) =>
    enRevision(find.widgetWithText(OutlinedButton, rotulo));

Finder frase(String texto) => enRevision(find.text(texto, findRichText: true));

String aviso(WidgetTester p) =>
    p.widget<Text>(find.byKey(const Key('revision-aviso'))).data!;

/// El botón que cierra la revisión.
Finder get cerrar => enRevision(find.widgetWithIcon(IconButton, Icons.close));

/// Si el foco del teclado está en [donde] o en algo que contiene.
bool enfocado(Finder donde) {
  final contexto = FocusManager.instance.primaryFocus?.context;
  final raices = donde.evaluate().toSet();
  if (contexto == null || raices.isEmpty) return false;
  var dentro = raices.contains(contexto);
  contexto.visitAncestorElements((padre) {
    dentro = dentro || raices.contains(padre);
    return !dentro;
  });
  return dentro;
}

/// Pulsa el tabulador hasta que el foco llega a [destino].
Future<void> tabularHasta(
  WidgetTester p,
  Finder destino, {
  bool atras = false,
}) async {
  for (var i = 0; i < 200 && !enfocado(destino); i++) {
    if (atras) await p.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await p.sendKeyEvent(LogicalKeyboardKey.tab);
    if (atras) await p.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await p.pump();
  }
  expect(enfocado(destino), isTrue, reason: 'No se llega con el tabulador.');
}

Future<void> pulsar(WidgetTester p, LogicalKeyboardKey tecla) async {
  await p.sendKeyEvent(tecla);
  await p.pumpAndSettle();
}

/// Toca algo de la lista, que puede no estar a la vista.
Future<void> tocar(WidgetTester p, Finder donde) async {
  await p.ensureVisible(donde);
  await p.pumpAndSettle();
  await p.tap(donde);
  await p.pumpAndSettle();
}

/// Abre la revisión desde los detalles, con el teclado.
Future<void> abrirRevision(WidgetTester p) async {
  await tabularHasta(p, find.byKey(acceso));
  await pulsar(p, LogicalKeyboardKey.enter);
  expect(find.byKey(dialogo), findsOneWidget);
}

const textoOrigen =
    'Revisar el [[Plan de viage|plan]] mañana.\n\n'
    'Y otra vez el [[Plan de viage|plan]], con calma.';

/// Un espacio con dos enlaces iguales a una nota que no existe, otro a una
/// sección ausente y, fuera de él, enlaces rotos que no son suyos.
List<Nota> boveda() => [
  nota('a', 'Alfa', '# Uno\n\nTexto.'),
  nota('o', 'Origen', textoOrigen),
  nota('p', 'Plan de viaje', '# Hoy\n\nTexto.'),
  nota('s', 'Secciones', 'Mira [[Plan de viaje#Mañana|lo de mañana]].'),
  nota('x', 'Plan de viajes', 'Va a [[Roto fuera]].', espacio: 'e'),
  nota('b', 'Plan del viaje', 'Va a [[Roto borrado]].', eliminada: true),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GestorIdiomas.instancia.cargar());

  group('Revisar los enlaces del espacio desde los detalles', () {
    testWidgets('Se abre con el teclado y enseña los enlaces de todo el '
        'espacio, por clases, con su frase y sus destinos', (p) async {
      final c = await controlador(boveda());
      final semantica = p.ensureSemantics();
      await montar(p, c);
      expect(
        p.getSemantics(find.byKey(acceso)),
        containsSemantics(
          label: 'REVISAR ENLACES DEL ESPACIO',
          isButton: true,
          hasTapAction: true,
          isFocusable: true,
        ),
      );
      expect(find.byKey(dialogo), findsNothing);
      await abrirRevision(p);
      expect(
        enRevision(find.text('Revisar enlaces de «Principal»')),
        findsOneWidget,
      );

      // La nota abierta es «Alfa», pero se revisa el espacio entero.
      expect(enRevision(find.text('Notas que no existen')), findsOneWidget);
      expect(enRevision(find.text('Secciones que no existen')), findsOneWidget);
      expect(enRevision(find.text('Destinos ambiguos')), findsNothing);
      expect(find.bySemanticsLabel('Notas que no existen: 2'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Secciones que no existen: 1'),
        findsOneWidget,
      );
      expect(alOrigen, findsNWidgets(3));

      // Cada uno, con su nota, su frase y lo que le pasa.
      expect(enRevision(find.text('Origen')), findsNWidgets(2));
      expect(frase('Revisar el plan mañana.'), findsOneWidget);
      expect(frase('Y otra vez el plan, con calma.'), findsOneWidget);
      expect(
        enRevision(
          find.text(
            'No hay ninguna nota llamada «Plan de viage» en este espacio.',
          ),
        ),
        findsNWidgets(2),
      );
      expect(enRevision(find.text('Secciones')), findsOneWidget);
      expect(frase('Mira lo de mañana.'), findsOneWidget);
      expect(
        enRevision(
          find.text(
            '«Plan de viaje» no tiene ninguna sección llamada «Mañana».',
          ),
        ),
        findsOneWidget,
      );

      // Destinos: el título parecido de este espacio, y los encabezados
      // reales de la nota. Ni el otro espacio ni la papelera asoman.
      expect(sugerencia('Plan de viaje'), findsNWidgets(2));
      expect(sugerencia('#Hoy'), findsOneWidget);
      expect(sugerencia('Sin sección'), findsOneWidget);
      expect(enRevision(find.byType(OutlinedButton)), findsNWidgets(4));
      expect(find.textContaining('Plan de viajes'), findsNothing);
      expect(find.textContaining('Plan del viaje'), findsNothing);
      expect(find.textContaining('Roto'), findsNothing);
      expect(
        find.bySemanticsLabel('Cambiar el destino por Plan de viaje#Hoy'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('Ir al enlace en «Secciones»'),
        findsOneWidget,
      );

      // Escape la cierra y el foco vuelve a donde estaba.
      await pulsar(p, LogicalKeyboardKey.escape);
      expect(find.byKey(dialogo), findsNothing);
      expect(enfocado(find.byKey(acceso)), isTrue);
      expect(c.notaPorId('o')!.contenido, textoOrigen);
      expect(p.takeException(), isNull);
      semantica.dispose();
    });

    testWidgets('«Ir al origen» cierra la revisión y abre la nota en ese '
        'enlace, sin cambiar nada', (p) async {
      final abiertas = <(String, int)>[];
      final c = await controlador(boveda());
      await montar(p, c, alMencion: (id, lugar) => abiertas.add((id, lugar)));
      await abrirRevision(p);
      // El segundo de los dos enlaces iguales.
      await tabularHasta(p, alOrigen.at(1));
      await pulsar(p, LogicalKeyboardKey.enter);
      expect(find.byKey(dialogo), findsNothing);
      expect(abiertas, [('o', textoOrigen.lastIndexOf('[[Plan de viage'))]);

      // También desde el cambio propuesto, antes de aplicarlo.
      await abrirRevision(p);
      await tabularHasta(p, sugerencia('#Hoy'));
      await pulsar(p, LogicalKeyboardKey.enter);
      expect(find.byKey(confirmacion), findsOneWidget);
      await tabularHasta(
        p,
        find.descendant(
          of: find.byKey(confirmacion),
          matching: find.widgetWithText(TextButton, 'Ir al origen'),
        ),
        atras: true,
      );
      await pulsar(p, LogicalKeyboardKey.enter);
      expect(find.byKey(confirmacion), findsNothing);
      expect(find.byKey(dialogo), findsNothing);
      expect(abiertas.last, ('s', 5));
      for (final una in boveda()) {
        expect(c.notaPorId(una.id)!.contenido, una.contenido);
      }
      expect(p.takeException(), isNull);
    });

    testWidgets('Sin quien la sitúe en el enlace, «Ir al origen» abre la '
        'nota', (p) async {
      final c = await controlador(boveda());
      await montar(p, c);
      await abrirRevision(p);
      expect(c.notaSeleccionada!.id, 'a');
      await tocar(p, alOrigen.last);
      expect(find.byKey(dialogo), findsNothing);
      expect(c.notaSeleccionada!.id, 's');
      expect(c.notaPorId('s')!.contenido, boveda()[3].contenido);
      expect(p.takeException(), isNull);
    });

    testWidgets('Antes de reparar se ve el cambio, y cancelar lo deja todo '
        'como estaba', (p) async {
      final c = await controlador(boveda());
      await montar(p, c);
      await abrirRevision(p);
      await tabularHasta(p, sugerencia('Plan de viaje').first);
      await pulsar(p, LogicalKeyboardKey.enter);

      // El enlace como está y como quedaría, con su alias.
      Finder enCambio(String texto) => find.descendant(
        of: find.byKey(confirmacion),
        matching: find.text(texto, findRichText: true),
      );
      expect(enCambio('Reparar enlace'), findsOneWidget);
      expect(enCambio('En «Origen»'), findsOneWidget);
      expect(enCambio('Revisar el plan mañana.'), findsOneWidget);
      expect(enCambio('[[Plan de viage|plan]]'), findsOneWidget);
      expect(enCambio('[[Plan de viaje|plan]]'), findsOneWidget);
      expect(c.notaPorId('o')!.contenido, textoOrigen);

      await tabularHasta(
        p,
        find.descendant(
          of: find.byKey(confirmacion),
          matching: find.widgetWithText(TextButton, 'Cancelar'),
        ),
        atras: true,
      );
      await pulsar(p, LogicalKeyboardKey.enter);
      expect(find.byKey(confirmacion), findsNothing);
      expect(find.byKey(dialogo), findsOneWidget);
      expect(c.notaPorId('o')!.contenido, textoOrigen);
      expect(c.versionesDe('o'), isEmpty);
      expect(alOrigen, findsNWidgets(3));
      expect(find.byKey(const Key('revision-aviso')), findsNothing);
      // El foco vuelve al destino que se había elegido.
      expect(enfocado(sugerencia('Plan de viaje').first), isTrue);

      // Con Escape, lo mismo.
      await pulsar(p, LogicalKeyboardKey.enter);
      expect(find.byKey(confirmacion), findsOneWidget);
      await pulsar(p, LogicalKeyboardKey.escape);
      expect(find.byKey(confirmacion), findsNothing);
      expect(find.byKey(dialogo), findsOneWidget);
      expect(c.notaPorId('o')!.contenido, textoOrigen);
      expect(p.takeException(), isNull);
    });

    testWidgets('Reparar cambia solo el enlace elegido, y se deshace con '
        'Ctrl+Z o con su botón', (p) async {
      final c = await controlador(boveda());
      await montar(p, c);
      await abrirRevision(p);

      // El segundo de los dos iguales, todo con el teclado. La confirmación
      // se abre con el foco en «Reparar».
      await tabularHasta(p, sugerencia('Plan de viaje').at(1));
      await pulsar(p, LogicalKeyboardKey.enter);
      expect(find.byKey(confirmacion), findsOneWidget);
      await pulsar(p, LogicalKeyboardKey.enter);
      expect(find.byKey(confirmacion), findsNothing);
      expect(
        c.notaPorId('o')!.contenido,
        'Revisar el [[Plan de viage|plan]] mañana.\n\n'
        'Y otra vez el [[Plan de viaje|plan]], con calma.',
      );
      expect(c.versionesDe('o').first.contenido, textoOrigen);
      expect(aviso(p), 'Enlace reparado en «Origen».');
      // Lo reparado sale de la lista y el foco pasa al que ocupa su sitio.
      expect(alOrigen, findsNWidgets(2));
      expect(frase('Y otra vez el plan, con calma.'), findsNothing);
      expect(enfocado(alOrigen.at(1)), isTrue);

      // Ctrl+Z desde cualquier parte de la revisión: el texto exacto.
      await p.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await p.sendKeyEvent(LogicalKeyboardKey.keyZ);
      await p.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await p.pumpAndSettle();
      expect(c.notaPorId('o')!.contenido, textoOrigen);
      expect(aviso(p), 'Cambio deshecho en «Origen».');
      expect(find.byKey(deshacer), findsNothing);
      expect(alOrigen, findsNWidgets(3));

      // Otra vez, ahora la sección, y se deshace con el botón.
      const antes = 'Mira [[Plan de viaje#Mañana|lo de mañana]].';
      await tabularHasta(p, sugerencia('#Hoy'));
      await pulsar(p, LogicalKeyboardKey.enter);
      await pulsar(p, LogicalKeyboardKey.enter);
      expect(
        c.notaPorId('s')!.contenido,
        'Mira [[Plan de viaje#Hoy|lo de mañana]].',
      );
      expect(aviso(p), 'Enlace reparado en «Secciones».');
      expect(alOrigen, findsNWidgets(2));
      // Era el último: el foco queda en el anterior.
      expect(enfocado(alOrigen.at(1)), isTrue);
      await tabularHasta(p, find.byKey(deshacer));
      await pulsar(p, LogicalKeyboardKey.enter);
      expect(c.notaPorId('s')!.contenido, antes);
      expect(aviso(p), 'Cambio deshecho en «Secciones».');
      expect(alOrigen, findsNWidgets(3));
      // El botón ya no está: el foco pasa al de cerrar.
      expect(enfocado(cerrar), isTrue);
      expect(c.notaPorId('o')!.contenido, textoOrigen);
      expect(p.takeException(), isNull);
    });

    testWidgets('Si la nota cambia después, deshacer no pisa lo escrito y lo '
        'dice', (p) async {
      final c = await controlador(boveda());
      await montar(p, c);
      await abrirRevision(p);
      await tocar(p, sugerencia('#Hoy'));
      await tocar(p, find.widgetWithText(FilledButton, 'Reparar'));
      const escrito = 'Antes. Mira [[Plan de viaje#Hoy|lo de mañana]].';
      c.actualizarContenido('s', escrito);
      await p.pumpAndSettle();
      await tocar(p, find.byKey(deshacer));
      expect(c.notaPorId('s')!.contenido, escrito);
      expect(
        aviso(p),
        'No se ha podido deshacer: «Secciones» ha cambiado después. Puedes '
        'recuperar una versión anterior en su historial.',
      );
      expect(find.byKey(deshacer), findsNothing);
      expect(p.takeException(), isNull);
    });

    testWidgets('Cuando no queda nada por revisar, lo dice', (p) async {
      final c = await controlador([
        nota('a', 'Alfa', 'Va a [[Beta]] y a [[Beta#Uno]].'),
        nota('b', 'Beta', '# Uno'),
      ]);
      await montar(p, c);
      await abrirRevision(p);
      expect(
        find.text(
          'Todos los enlaces de este espacio llevan a notas y secciones que '
          'existen.',
        ),
        findsOneWidget,
      );
      expect(alOrigen, findsNothing);
      // Lo que se rompa mientras está abierta aparece.
      expect(c.renombrarNota('b', 'Gamma'), isNull);
      c.actualizarContenido('a', 'Va a [[Beta]].');
      await p.pumpAndSettle();
      expect(alOrigen, findsOneWidget);
      expect(sugerencia('Gamma'), findsNothing);
      expect(
        find.text('Ninguna nota de este espacio tiene un título parecido.'),
        findsOneWidget,
      );
    });

    testWidgets('Un título repetido y una lectura ambigua van juntos, y de '
        'las notas con el mismo título se abre la que se elija', (p) async {
      final abiertas = <(String, int)>[];
      final c = await controlador([
        nota('o', 'Origen', 'Ver [[ideas]].\n\n![[Plan#Hoy]]'),
        nota('i1', 'Ideas', 'Primera.', carpeta: 'Trabajo'),
        nota('i2', 'IDEAS', 'Segunda.'),
        nota('p', 'Plan', '# Hoy\n\nTexto.'),
        nota('h', 'Plan#Hoy', 'Otra nota.'),
      ]);
      final semantica = p.ensureSemantics();
      await montar(p, c, alMencion: (id, lugar) => abiertas.add((id, lugar)));
      await abrirRevision(p);
      expect(enRevision(find.text('Destinos ambiguos')), findsOneWidget);
      expect(find.bySemanticsLabel('Destinos ambiguos: 2'), findsOneWidget);
      expect(enRevision(find.text('Notas que no existen')), findsNothing);
      expect(
        enRevision(
          find.text(
            'Hay 2 notas llamadas «Ideas» en este espacio y el enlace abre '
            'la primera. Cambia el título de las demás para distinguirlas.',
          ),
        ),
        findsOneWidget,
      );
      expect(
        enRevision(
          find.text(
            'Se puede leer de más de una forma. Ahora abre la nota '
            '«Plan#Hoy».',
          ),
        ),
        findsOneWidget,
      );
      expect(enRevision(find.text('Nota incrustada')), findsOneWidget);

      // La otra lectura se repara conservando la incrustación.
      await tocar(p, sugerencia('La sección «Hoy» de «Plan»'));
      expect(find.text('![[Plan#Hoy]]'), findsOneWidget);
      expect(find.text('![[Plan #Hoy]]'), findsOneWidget);
      await tocar(p, find.widgetWithText(FilledButton, 'Reparar'));
      expect(c.notaPorId('o')!.contenido, 'Ver [[ideas]].\n\n![[Plan #Hoy]]');
      final llega = c.resolverEnlace('Plan #Hoy', origen: c.notaPorId('o'))!;
      expect((llega.nota.id, llega.seccion), ('p', 'Hoy'));
      expect(alOrigen, findsOneWidget);

      // Ningún enlace distingue dos notas con el mismo título: se abren.
      expect(sugerencia('Ideas · Trabajo'), findsOneWidget);
      await tocar(p, sugerencia('IDEAS · Sin carpeta'));
      expect(find.byKey(dialogo), findsNothing);
      expect(abiertas, [('i2', 0)]);
      expect(p.takeException(), isNull);
      semantica.dispose();
    });

    testWidgets('Con muchas notas se lee por tandas, y volver a abrirla solo '
        'relee lo que ha cambiado', (p) async {
      // Tres notas llenan una tanda: las ocho necesitan tres.
      final relleno = 'x' * (RevisionEnlaces.tandaHabitual ~/ 3);
      final c = await controlador([
        nota('a', 'Alfa', ''),
        for (var i = 0; i < 8; i++)
          nota('n$i', 'Nota $i', '[[Nadie]] $relleno'),
      ]);
      var leidos = 0;
      List<EnlaceEscrito> contar(String fuente) {
        leidos++;
        return RevisionEnlaces.enlacesDe(fuente);
      }

      await montar(p, c, leer: contar);
      expect(leidos, 0, reason: 'Sin abrirla no se lee nada.');
      await p.tap(find.byKey(acceso));
      await p.pump();
      // La nota vacía y tres de las llenas.
      expect(leidos, 4);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      // Al final de la lista, que aún no está a la vista, también se dice.
      final buscando = find.text(
        'Buscando en el resto de las notas…',
        skipOffstage: false,
      );
      expect(buscando, findsOneWidget);
      expect(enRevision(find.text('3')), findsOneWidget);
      await p.pump();
      expect(leidos, 7);
      await p.pumpAndSettle();
      expect(leidos, 9);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(buscando, findsNothing);
      expect(enRevision(find.text('8')), findsOneWidget);

      // Reconstruir sin que cambie ninguna nota no lee nada.
      for (var i = 0; i < 5; i++) {
        c.configurar('prueba', i);
        await p.pumpAndSettle();
      }
      c.alternarFavorita('n3');
      await p.pumpAndSettle();
      expect(leidos, 9);

      // Cerrarla y volver a abrirla, tampoco; editar una nota, solo esa.
      await pulsar(p, LogicalKeyboardKey.escape);
      c.actualizarContenido('n5', 'Ya no enlaza.');
      await p.pumpAndSettle();
      expect(leidos, 9);
      await p.tap(find.byKey(acceso));
      await p.pumpAndSettle();
      expect(leidos, 10);
      expect(enRevision(find.text('7')), findsOneWidget);
      expect(p.takeException(), isNull);
    });

    testWidgets('En pantallas táctiles estrechas todo mide 48 de alto y '
        'cabe', (p) async {
      final c = await controlador(boveda());
      await montar(p, c, tamano: const Size(360, 720));
      expect(p.getSize(find.byKey(acceso)).height, 48);
      await p.tap(find.byKey(acceso));
      await p.pumpAndSettle();
      expect(p.getSize(alOrigen.first).height, 48);
      expect(p.getSize(sugerencia('Plan de viaje').first).height, 48);
      expect(p.getSize(cerrar).height, greaterThanOrEqualTo(48));
      await tocar(p, sugerencia('Plan de viaje').first);
      for (final rotulo in ['Ir al origen', 'Cancelar']) {
        final boton = find.descendant(
          of: find.byKey(confirmacion),
          matching: find.widgetWithText(TextButton, rotulo),
        );
        expect(p.getSize(boton).height, 48);
      }
      expect(
        p.getSize(find.widgetWithText(FilledButton, 'Reparar')).height,
        48,
      );
      await tocar(p, find.widgetWithText(FilledButton, 'Reparar'));
      expect(p.getSize(find.byKey(deshacer)).height, 48);
      expect(p.takeException(), isNull);
    });

    testWidgets('Con ratón, el acceso es compacto como los demás apartados', (
      p,
    ) async {
      final c = await controlador(boveda());
      // Con sitio para que el rótulo quepa en una línea.
      await montar(p, c, ancho: 480);
      expect(p.getSize(find.byKey(acceso)).height, lessThan(36));
      await p.tap(find.byKey(acceso));
      await p.pumpAndSettle();
      expect(find.byKey(dialogo), findsOneWidget);
      expect(p.takeException(), isNull);
    }, variant: TargetPlatformVariant.only(TargetPlatform.linux));
  });
}
