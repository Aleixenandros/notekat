// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/dominio/boveda.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';
import 'package:notekat/interfaz/modulos/planificacion/dialogos_plan.dart';

import 'soporte/repositorio_memoria.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GestorIdiomas.instancia.cargar());

  testWidgets('Una nota vinculada en la papelera se explica y se recupera', (
    p,
  ) async {
    GestorIdiomas.instancia.actual = 'es';
    final c = ControladorBoveda(
      RepositorioMemoria()..guardada = Boveda(notas: const []),
    );
    await c.inicializar();
    addTearDown(c.dispose);
    final nota = c.crearNota(titulo: 'Acta', contenido: 'Texto');
    c.enviarPapelera(nota.id);
    await p.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DialogoTarea(
            controlador: c,
            titulo: 'Revisar',
            notas: [nota.id],
          ),
        ),
      ),
    );
    await p.pumpAndSettle();
    expect(
      find.text(
        '«Acta» está en la papelera. Restáurala para volver a abrirla.',
      ),
      findsOneWidget,
    );
    final restaurar = find.widgetWithText(TextButton, 'Restaurar');
    await p.ensureVisible(restaurar);
    await p.pumpAndSettle();
    await p.tap(restaurar);
    await p.pumpAndSettle();
    expect(c.notaPorId(nota.id)!.eliminada, isFalse);
    expect(
      find.byKey(ValueKey('vinculada-en-papelera-${nota.id}')),
      findsNothing,
    );
    expect(p.takeException(), isNull);
  });
}
