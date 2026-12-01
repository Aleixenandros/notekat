// ignore_for_file: deprecated_member_use
import 'package:flutter/gestures.dart';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/aplicacion_notekat.dart';
import 'package:notekat/dominio/boveda.dart';
import 'package:notekat/dominio/nota.dart';
import 'package:notekat/dominio/ruta_carpeta.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';

import 'soporte/repositorio_memoria.dart';

Nota nota(String id, [String carpeta = '']) => Nota(
  id: id,
  titulo: 'Nota $id',
  contenido: 'Contenido $id',
  carpeta: carpeta,
  creadaEl: DateTime(2026),
  modificadaEl: DateTime(2026),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GestorIdiomas.instancia.cargar());

  Future<(ControladorBoveda, RepositorioMemoria)> crear({
    List<Nota> notas = const [],
    List<String> carpetas = const [],
  }) async {
    final repositorio = RepositorioMemoria()
      ..guardada = Boveda(notas: notas, carpetas: carpetas);
    final c = ControladorBoveda(repositorio);
    addTearDown(c.dispose);
    await c.inicializar();
    return (c, repositorio);
  }

  List<String> filas(ControladorBoveda c) => [
    for (final f in c.arbol)
      '${'  ' * f.nivel}${f.nota?.id ?? '${RutaCarpeta.nombre(f.carpeta!)}/${f.cantidad}'}',
  ];

  test('El árbol anida, ordena y cuenta las subcarpetas', () async {
    final (c, _) = await crear(
      notas: [nota('a', 'Uno/Dos/Tres'), nota('b', 'Uno'), nota('c')],
      carpetas: ['Uno 2', 'Árbol'],
    );
    // «Uno/Dos» existe porque contiene otra; «Uno 2» no se mete en medio.
    expect(c.carpetas, ['Árbol', 'Uno', 'Uno/Dos', 'Uno/Dos/Tres', 'Uno 2']);
    expect(filas(c), [
      'Árbol/0',
      'Uno/2',
      '  Dos/1',
      '    Tres/1',
      '      a',
      '  b',
      'Uno 2/0',
      'c',
    ]);
    c.alternarCarpeta('Uno');
    expect(filas(c), ['Árbol/0', 'Uno/2', 'Uno 2/0', 'c']);
    expect(c.notasListadas.map((n) => n.id), ['c']);
    c.desplegarCarpeta('Uno/Dos/Tres');
    expect(c.carpetasPlegadas, isEmpty);
    c.cambiarFiltro(FiltroNotas.todas, enCarpeta: 'Uno');
    expect(c.notasVisibles.map((n) => n.id).toSet(), {'a', 'b'});
    expect(c.notasDeCarpeta('Uno/Dos').map((n) => n.id), ['a']);
  });

  test('Crea, renombra, mueve y elimina conservando el contenido', () async {
    final (c, repositorio) = await crear(notas: [nota('a', 'Uno')]);
    expect(c.anadirCarpeta('Dos', dentroDe: 'Uno'), isNull);
    expect(c.anadirCarpeta('dos', dentroDe: 'Uno'), isNotNull);
    expect(c.anadirCarpeta(' uno / Dos / Tres '), isNull);
    expect(c.carpetas, ['Uno', 'Uno/Dos', 'Uno/Dos/Tres']);
    c.moverNota('a', 'Uno/Dos/Tres');

    expect(c.renombrarCarpeta('Uno/Dos', 'x/y'), isNotNull);
    expect(c.renombrarCarpeta('Uno/Dos', 'Segunda'), isNull);
    expect(c.notaPorId('a')!.carpeta, 'Uno/Segunda/Tres');

    expect(c.moverCarpeta('Uno', 'Uno/Segunda'), isNotNull);
    expect(c.moverCarpeta('Uno/Segunda', ''), isNull);
    // Al vaciarse, la de origen no desaparece.
    expect(c.carpetas, ['Segunda', 'Segunda/Tres', 'Uno']);
    expect(c.anadirCarpeta('Tres', dentroDe: 'Uno'), isNull);
    expect(c.moverCarpeta('Segunda/Tres', 'Uno'), isNotNull);

    c.alternarCarpeta('Segunda/Tres');
    c.cambiarFiltro(FiltroNotas.todas, enCarpeta: 'Segunda/Tres');
    c.eliminarCarpeta('Segunda');
    expect(c.carpetas, ['Tres', 'Uno', 'Uno/Tres']);
    expect(c.notaPorId('a')!.carpeta, 'Tres');
    expect(c.carpeta, 'Tres');
    expect(c.carpetasPlegadas, {'Tres'});

    c.moverNota('a', 'Uno/Tres');
    c.alternarCarpeta('Uno/Tres');
    c.eliminarCarpeta('Uno/Tres');
    expect(c.notaPorId('a')!.carpeta, 'Uno');
    expect(c.carpetasPlegadas, {'Tres'});
    await c.guardarPendientes();
    final reabierto = ControladorBoveda(repositorio);
    addTearDown(reabierto.dispose);
    await reabierto.inicializar();
    expect(reabierto.carpetas, ['Tres', 'Uno']);
  });

  test(
    'Un nombre antiguo con barras sueltas sigue siendo una carpeta',
    () async {
      final (c, _) = await crear(notas: [nota('a', 'A / B')], carpetas: ['A']);
      expect(filas(c), ['A/0', 'A / B/1', '  a']);
      expect(c.moverCarpeta('A / B', 'A'), isNotNull);
      expect(c.renombrarCarpeta('A / B', 'A y B'), isNull);
      expect(c.notaPorId('a')!.carpeta, 'A y B');
    },
  );

  Future<ControladorBoveda> preparar(WidgetTester p) async {
    p.view.devicePixelRatio = 1;
    p.view.physicalSize = const Size(1440, 900);
    addTearDown(p.view.reset);
    GestorIdiomas.instancia.actual = 'es';
    final (c, _) = await crear(
      notas: [nota('a', 'Uno'), nota('b')],
      carpetas: ['Uno', 'Dos'],
    );
    await p.pumpWidget(AplicacionNotekat(controller: c));
    await p.pumpAndSettle();
    return c;
  }

  Future<void> menu(WidgetTester p, String clave, String accion) async {
    await p.tap(
      find.byKey(ValueKey(clave)),
      buttons: kSecondaryButton,
      kind: PointerDeviceKind.mouse,
    );
    await p.pumpAndSettle();
    await p.tap(find.widgetWithText(MenuItemButton, accion));
    await p.pumpAndSettle();
  }

  testWidgets('El menú de una carpeta crea subcarpetas y la mueve', (p) async {
    final c = await preparar(p);
    await menu(p, 'carpeta-Uno', 'Nueva carpeta');
    await p.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      'Dentro',
    );
    await p.tap(find.text('Guardar'));
    await p.pumpAndSettle();
    final dentro = find.byKey(const ValueKey('carpeta-Uno/Dentro'));
    expect(
      p
          .getTopLeft(
            find.descendant(of: dentro, matching: find.text('Dentro')),
          )
          .dx,
      greaterThan(p.getTopLeft(find.text('Uno').first).dx),
    );
    await menu(p, 'carpeta-Uno/Dentro', 'Mover carpeta');
    await p.tap(find.widgetWithText(SimpleDialogOption, 'Dos'));
    await p.pumpAndSettle();
    expect(c.carpetas, ['Dos', 'Dos/Dentro', 'Uno']);
    await menu(p, 'carpeta-Dos/Dentro', 'Mover a la raíz');
    expect(c.carpetas, ['Dentro', 'Dos', 'Uno']);
    expect(p.takeException(), isNull);
  });

  testWidgets('Las notas y carpetas se arrastran con el ratón', (p) async {
    final c = await preparar(p);
    Future<void> arrastrar(Finder desde, Finder hasta) async {
      final gesto = await p.startGesture(
        p.getCenter(desde),
        kind: PointerDeviceKind.mouse,
      );
      await p.pump();
      await gesto.moveBy(const Offset(12, 4));
      await p.pump();
      await gesto.moveTo(p.getCenter(hasta));
      await p.pump();
      await gesto.up();
      await p.pumpAndSettle();
    }

    final uno = find.byKey(const ValueKey('carpeta-Uno'));
    final dos = find.byKey(const ValueKey('carpeta-Dos'));
    await arrastrar(find.byKey(const ValueKey('nota-b')), dos);
    expect(c.notaPorId('b')!.carpeta, 'Dos');
    await arrastrar(uno, dos);
    expect(c.notaPorId('a')!.carpeta, 'Dos/Uno');
    await arrastrar(
      find.byKey(const ValueKey('carpeta-Dos/Uno')),
      find.text('NOTAS'),
    );
    expect(c.notaPorId('a')!.carpeta, 'Uno');

    // El hueco de la lista es la raíz, pero soltar en la propia carpeta no.
    await arrastrar(uno, dos);
    final dentro = find.byKey(const ValueKey('carpeta-Dos/Uno'));
    await arrastrar(dentro, dos);
    expect(c.notaPorId('a')!.carpeta, 'Dos/Uno');
    await arrastrar(dentro, find.byKey(const Key('arbol-notas')));
    expect(c.notaPorId('a')!.carpeta, 'Uno');
    expect(p.takeException(), isNull);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  testWidgets('El aviso de la papelera se cierra solo', (p) async {
    await preparar(p);
    await menu(p, 'nota-b', 'Mover a la papelera');
    expect(find.text('Deshacer'), findsOneWidget);
    await p.pump(const Duration(seconds: 7));
    await p.pumpAndSettle();
    expect(find.text('Deshacer'), findsNothing);
  });
}
