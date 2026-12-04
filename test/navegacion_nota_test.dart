// ignore_for_file: deprecated_member_use
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/aplicacion_notekat.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';
import 'package:notekat/interfaz/componentes/editor_nota.dart';
import 'package:notekat/interfaz/componentes/lectura_markdown.dart';

import 'soporte/repositorio_memoria.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GestorIdiomas.instancia.cargar());

  final relleno = List.generate(
    40,
    (i) => 'Párrafo de relleno $i.',
  ).join('\n\n');
  final contenido =
      '# Inicio\n\n$relleno\n\n## Repetido\n\nPrimero.\n\n$relleno\n\n'
      '## Repetido\n\nSegundo, el buscado.\n\n$relleno';

  Future<ControladorBoveda> preparar(WidgetTester p, ModoEditor modo) async {
    p.view.devicePixelRatio = 1;
    p.view.physicalSize = const Size(1280, 800);
    addTearDown(p.view.reset);
    GestorIdiomas.instancia.actual = 'es';
    final c = ControladorBoveda(RepositorioMemoria());
    await c.inicializar();
    addTearDown(c.dispose);
    c.crearNota(titulo: 'Larga', contenido: contenido);
    c.cambiarModoEditor(modo);
    await p.pumpWidget(AplicacionNotekat(controller: c));
    await p.pumpAndSettle();
    return c;
  }

  EstadoEditorNota editor(WidgetTester p) =>
      p.state<EstadoEditorNota>(find.byType(EditorNota));

  testWidgets('En la lectura, el índice lleva al encabezado sin cambiar de '
      'modo', (p) async {
    final c = await preparar(p, ModoEditor.leer);
    final segundo = c.notaSeleccionada!.encabezados.last;
    editor(p).irAEncabezado(segundo.offset);
    await p.pumpAndSettle();
    expect(c.modoEditor, ModoEditor.leer);
    // Es el segundo «Repetido» el que queda arriba, no el primero.
    final parrafo = find.descendant(
      of: find.byType(CuerpoLectura),
      matching: find.text('Segundo, el buscado.', findRichText: true),
    );
    final y = p.getTopLeft(parrafo).dy;
    expect(y, inInclusiveRange(0, 300));
    final primero = find.descendant(
      of: find.byType(CuerpoLectura),
      matching: find.text('Primero.', findRichText: true),
    );
    expect(primero.hitTestable(), findsNothing);
  });

  testWidgets('Buscar en la nota no cierra la vista dividida', (p) async {
    final c = await preparar(p, ModoEditor.dividir);
    editor(p).buscarTexto('buscado');
    await p.pumpAndSettle();
    expect(c.modoEditor, ModoEditor.dividir);
  });

  testWidgets('Al escribir, el encabezado queda arriba con el cursor en él', (
    p,
  ) async {
    final c = await preparar(p, ModoEditor.editar);
    final segundo = c.notaSeleccionada!.encabezados.last;
    editor(p).irAEncabezado(segundo.offset);
    await p.pumpAndSettle();
    expect(c.modoEditor, ModoEditor.editar);
    final campo = p.state<EditableTextState>(find.byType(EditableText).last);
    expect(campo.textEditingValue.selection.baseOffset, segundo.offset);
    final caret = campo.renderEditable.localToGlobal(
      campo.renderEditable
          .getLocalRectForCaret(TextPosition(offset: segundo.offset))
          .topLeft,
    );
    expect(caret.dy, inInclusiveRange(0, 300));
  });

  testWidgets('Negrita y cursiva no tocan la nota fuera del texto', (p) async {
    final c = await preparar(p, ModoEditor.leer);
    for (final tecla in [LogicalKeyboardKey.keyB, LogicalKeyboardKey.keyI]) {
      await p.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await p.sendKeyEvent(tecla);
      await p.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await p.pumpAndSettle();
    }
    expect(c.notaSeleccionada!.contenido, contenido);
    expect(c.modoEditor, ModoEditor.leer);
  });
}
