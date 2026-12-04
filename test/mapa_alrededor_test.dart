// ignore_for_file: deprecated_member_use
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/aplicacion_notekat.dart';
import 'package:notekat/dominio/boveda.dart';
import 'package:notekat/dominio/nota.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';

import 'soporte/repositorio_memoria.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GestorIdiomas.instancia.cargar());

  testWidgets('El mapa enseña una nota con sus conexiones directas y vuelve '
      'al completo', (p) async {
    p.view.devicePixelRatio = 1;
    p.view.physicalSize = const Size(1400, 900);
    addTearDown(p.view.reset);
    GestorIdiomas.instancia.actual = 'es';
    Nota nota(String id, String contenido) => Nota(
      id: id,
      titulo: id.toUpperCase(),
      contenido: contenido,
      creadaEl: DateTime(2026),
      modificadaEl: DateTime(2026),
    );
    final c = ControladorBoveda(
      RepositorioMemoria()
        ..guardada = Boveda(
          notas: [
            nota('a', 'Va a [[B]].'),
            nota('b', 'Va a [[D]].'),
            nota('c', 'Cita [[A]].'),
            nota('d', 'Suelta.'),
          ],
          idSeleccionada: 'a',
        ),
    );
    await c.inicializar();
    addTearDown(c.dispose);
    await p.pumpWidget(AplicacionNotekat(controller: c));
    await p.pumpAndSettle();
    Finder nodo(String id) => find.byKey(ValueKey('nodo-$id'));

    // Desde el menú de la paleta o de la nota se llega igual.
    c.mostrarMapaAlrededor('a');
    await p.pumpAndSettle();
    expect(find.text('Alrededor de «A»'), findsOneWidget);
    expect(nodo('a'), findsOneWidget);
    expect(nodo('b'), findsOneWidget);
    expect(nodo('c'), findsOneWidget);
    expect(nodo('d'), findsNothing);

    // Con el botón derecho se centra en otra.
    await p.tap(
      nodo('b'),
      buttons: kSecondaryButton,
      kind: PointerDeviceKind.mouse,
    );
    await p.pumpAndSettle();
    expect(c.mapaAlrededor, 'b');
    expect(nodo('d'), findsOneWidget);
    expect(nodo('c'), findsNothing);

    await p.tap(find.byKey(const Key('mapa-completo')));
    await p.pumpAndSettle();
    expect(c.mapaAlrededor, isNull);
    for (final id in ['a', 'b', 'c', 'd']) {
      expect(nodo(id), findsOneWidget);
    }
    // Tocar un nodo sigue abriendo su nota.
    await p.tap(nodo('c'));
    await p.pumpAndSettle();
    expect(c.notaSeleccionada!.id, 'c');
    expect(c.mapaVisible, isFalse);
    expect(p.takeException(), isNull);
  });
}
