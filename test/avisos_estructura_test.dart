// ignore_for_file: deprecated_member_use
// AUD-25: escribir no reconstruye la interfaz entera.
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

  Future<ControladorBoveda> pantalla(WidgetTester p) async {
    p.view.physicalSize = const Size(1440, 900);
    p.view.devicePixelRatio = 1;
    addTearDown(p.view.reset);
    GestorIdiomas.instancia.actual = 'es';
    final c = ControladorBoveda(
      RepositorioMemoria()
        ..guardada = Boveda(
          notas: [
            Nota(
              id: 'a',
              titulo: 'A',
              contenido: 'Uno dos',
              creadaEl: DateTime(2026),
              modificadaEl: DateTime(2026),
            ),
          ],
          idSeleccionada: 'a',
        ),
    );
    addTearDown(c.dispose);
    await c.inicializar();
    await p.pumpWidget(AplicacionNotekat(controller: c));
    await p.pumpAndSettle();
    return c;
  }

  testWidgets('La vista dividida y el pie siguen cada pulsación', (p) async {
    final c = await pantalla(p);
    c.cambiarModoEditor(ModoEditor.dividir);
    await p.pumpAndSettle();
    expect(find.text('2 palabras'), findsOneWidget);
    await p.enterText(
      find.byKey(const Key('markdown-editor')),
      'Uno dos tres **cuatro**',
    );
    await p.pump();
    expect(find.text('4 palabras'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is RichText &&
            w.text.toPlainText().contains('cuatro') &&
            !w.text.toPlainText().contains('**'),
      ),
      findsWidgets,
    );
  });

  testWidgets('Un cambio de texto de fuera llega al editor', (p) async {
    final c = await pantalla(p);
    c.cambiarModoEditor(ModoEditor.editar);
    await p.pumpAndSettle();
    await p.enterText(find.byKey(const Key('markdown-editor')), 'Mío');
    await p.pump();
    // Como una casilla marcada desde otro sitio.
    c.actualizarContenido('a', 'Mío y de fuera');
    await p.pump();
    final campo = p.widget<TextField>(find.byKey(const Key('markdown-editor')));
    expect(campo.controller!.text, 'Mío y de fuera');
    // Y lo siguiente que se escribe parte de ahí.
    await p.enterText(
      find.byKey(const Key('markdown-editor')),
      'Mío y de fuera, y más',
    );
    await p.pump();
    expect(c.notaPorId('a')!.contenido, 'Mío y de fuera, y más');
  });

  test('Cambiar solo el texto no avisa a la estructura', () async {
    final c = ControladorBoveda(
      RepositorioMemoria()
        ..guardada = Boveda(
          notas: [
            Nota(
              id: 'a',
              titulo: 'A',
              contenido: 'Hola',
              creadaEl: DateTime(2026),
              modificadaEl: DateTime(2026),
            ),
          ],
        ),
    );
    await c.inicializar();
    addTearDown(() async {
      await c.guardarPendientes();
      c.dispose();
    });
    var todos = 0;
    var estructura = 0;
    c.addListener(() => todos++);
    c.avisosEstructura.addListener(() => estructura++);

    c.actualizarContenido('a', 'Hola, mundo');
    expect((todos, estructura), (1, 0));

    c.renombrarNota('a', 'B');
    expect((todos, estructura), (2, 1));
    c.cambiarBusqueda('mundo');
    expect((todos, estructura), (3, 2));
    // Tras un cambio de texto, lo siguiente vuelve a avisar.
    c.actualizarContenido('a', 'Otra cosa');
    c.configurar('tema', 'bosque');
    expect((todos, estructura), (5, 3));
  });
}
