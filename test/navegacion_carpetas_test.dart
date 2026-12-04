// ignore_for_file: deprecated_member_use
// AUD-08: localizar, mover y recuperar una nota en el árbol de carpetas.
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/aplicacion_notekat.dart';
import 'package:notekat/dominio/boveda.dart';
import 'package:notekat/dominio/nota.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';

import 'soporte/repositorio_memoria.dart';

Nota _nota(String id, [String carpeta = '']) => Nota(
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

  /// Muchas notas sueltas delante y la buscada al fondo de una carpeta
  /// plegada.
  Future<ControladorBoveda> preparar(WidgetTester p) async {
    p.view.devicePixelRatio = 1;
    p.view.physicalSize = const Size(1440, 900);
    addTearDown(p.view.reset);
    GestorIdiomas.instancia.actual = 'es';
    final c = ControladorBoveda(
      RepositorioMemoria()
        ..guardada = Boveda(
          notas: [
            for (var i = 0; i < 80; i++) _nota('n$i', 'Zeta'),
            _nota('buscada', 'Archivo/2025'),
            _nota('otra', 'Destino'),
          ],
          carpetas: ['Archivo', 'Archivo/2025', 'Destino', 'Zeta'],
          idSeleccionada: 'n0',
        ),
    );
    addTearDown(c.dispose);
    await c.inicializar();
    c.alternarCarpeta('Archivo');
    c.alternarCarpeta('Destino');
    await p.pumpWidget(AplicacionNotekat(controller: c));
    await p.pumpAndSettle();
    return c;
  }

  /// La fila está dentro de la parte visible del árbol.
  bool seVe(WidgetTester p, String id) {
    final fila = find.byKey(ValueKey('nota-$id'));
    if (fila.evaluate().isEmpty) return false;
    final arbol = p.getRect(find.byKey(const Key('arbol-notas')));
    final rect = p.getRect(fila);
    return rect.top >= arbol.top - 1 && rect.bottom <= arbol.bottom + 1;
  }

  testWidgets('Abrir una nota desde fuera la muestra en el árbol', (p) async {
    final c = await preparar(p);
    expect(seVe(p, 'buscada'), isFalse);
    // Como desde una pestaña, la apertura rápida o un enlace.
    c.seleccionarNota('buscada');
    await p.pumpAndSettle();
    expect(c.carpetasPlegadas, isNot(contains('Archivo')));
    expect(seVe(p, 'buscada'), isTrue);

    // Volver a una nota de arriba también la trae a la vista.
    c.seleccionarNota('n0');
    await p.pumpAndSettle();
    expect(seVe(p, 'n0'), isTrue);
    expect(p.takeException(), isNull);
  });

  testWidgets('Los resultados de búsqueda dicen en qué carpeta está', (
    p,
  ) async {
    final c = await preparar(p);
    c.cambiarBusqueda('Contenido buscada');
    await p.pumpAndSettle();
    expect(
      find.textContaining('Archivo › 2025 · Contenido buscada'),
      findsOneWidget,
    );
    // Abierta desde los resultados, al limpiar la búsqueda sigue a la vista.
    await p.tap(find.text('Nota buscada'));
    await p.pumpAndSettle();
    c.cambiarBusqueda('');
    await p.pumpAndSettle();
    expect(seVe(p, 'buscada'), isTrue);
  });

  testWidgets('Mover a una carpeta plegada no la hace desaparecer', (p) async {
    final c = await preparar(p);
    await p.tap(
      find.byKey(const ValueKey('nota-n0')),
      buttons: kSecondaryButton,
      kind: PointerDeviceKind.mouse,
    );
    await p.pumpAndSettle();
    await p.tap(find.widgetWithText(MenuItemButton, 'Mover a carpeta'));
    await p.pumpAndSettle();
    await p.tap(find.widgetWithText(SimpleDialogOption, 'Destino'));
    await p.pumpAndSettle();
    expect(c.notaPorId('n0')!.carpeta, 'Destino');
    expect(c.carpetasPlegadas, isNot(contains('Destino')));
    expect(seVe(p, 'n0'), isTrue);
  });

  testWidgets('Restaurar de la papelera la deja a la vista en su carpeta', (
    p,
  ) async {
    final c = await preparar(p);
    c.enviarNotasPapelera(['buscada']);
    expect(c.carpetasPlegadas, contains('Archivo'));
    c.cambiarFiltro(FiltroNotas.papelera);
    await p.pumpAndSettle();
    // En la papelera también se ve de qué carpeta viene.
    expect(find.textContaining('Archivo › 2025'), findsOneWidget);
    c.restaurarNotas(['buscada']);
    await p.pumpAndSettle();
    expect(seVe(p, 'buscada'), isTrue);
  });
}
