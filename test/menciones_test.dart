// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/aplicacion_notekat.dart';
import 'package:notekat/dominio/boveda.dart';
import 'package:notekat/dominio/mencion_enlace.dart';
import 'package:notekat/dominio/nota.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';

import 'soporte/repositorio_memoria.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GestorIdiomas.instancia.cargar());

  test('Las menciones se encuentran fuera del código y sin el Markdown', () {
    const fuente =
        '# Título\n\n```\n[[Destino]] en código\n```\n\n'
        '- [ ] Revisar [[destino|la otra nota]] mañana con [[Otra]].\n'
        'Y `[[Destino]]` en línea no cuenta, pero [[Destino]] sí.';
    final menciones = SintaxisEnlaceInterno.menciones(fuente, 'Destino');
    expect(menciones, hasLength(2));
    final primera = MencionEnlace.extraer(fuente, menciones.first);
    expect(primera.texto, 'Revisar la otra nota mañana con Otra.');
    expect(
      primera.texto.substring(primera.inicio, primera.fin),
      'la otra nota',
    );
    final segunda = MencionEnlace.extraer(fuente, menciones.last);
    expect(segunda.texto.substring(segunda.inicio, segunda.fin), 'Destino');

    // Una línea larga se recorta alrededor de la mención.
    final larga = '${'palabra ' * 60}[[Destino]]${' final' * 40}';
    final recorte = MencionEnlace.extraer(
      larga,
      SintaxisEnlaceInterno.menciones(larga, 'Destino').single,
    );
    expect(recorte.texto.length, lessThanOrEqualTo(162));
    expect(recorte.texto, startsWith('…'));
    expect(recorte.texto, endsWith('…'));
    expect(recorte.texto.substring(recorte.inicio, recorte.fin), 'Destino');
  });

  testWidgets('Pulsar una mención abre la nota de origen en ella', (p) async {
    p.view.devicePixelRatio = 1;
    p.view.physicalSize = const Size(1400, 900);
    addTearDown(p.view.reset);
    GestorIdiomas.instancia.actual = 'es';
    final relleno = List.generate(60, (i) => 'Párrafo $i.').join('\n\n');
    final origen = '$relleno\n\nAquí se cita [[Destino]] por fin.';
    Nota nota(String id, String titulo, String contenido) => Nota(
      id: id,
      titulo: titulo,
      contenido: contenido,
      creadaEl: DateTime(2026),
      modificadaEl: DateTime(2026),
    );
    final c = ControladorBoveda(
      RepositorioMemoria()
        ..guardada = Boveda(
          notas: [
            nota('destino', 'Destino', 'Hola.'),
            nota('origen', 'Origen', origen),
          ],
          idSeleccionada: 'destino',
        ),
    );
    await c.inicializar();
    addTearDown(c.dispose);
    c.cambiarModoEditor(ModoEditor.editar);
    await p.pumpWidget(AplicacionNotekat(controller: c));
    await p.pumpAndSettle();
    if (find.text('ENLACES ENTRANTES').evaluate().isEmpty) {
      await p.tap(find.byTooltip('Mostrar detalles'));
      await p.pumpAndSettle();
    }
    final frase = find.text(
      'Aquí se cita Destino por fin.',
      findRichText: true,
    );
    expect(frase, findsOneWidget);
    await p.tap(frase);
    await p.pumpAndSettle();
    expect(c.notaSeleccionada!.id, 'origen');
    final campo = p.state<EditableTextState>(find.byType(EditableText).last);
    expect(
      campo.textEditingValue.selection.baseOffset,
      origen.indexOf('[[Destino]]'),
    );
    final caret = campo.renderEditable.localToGlobal(
      campo.renderEditable
          .getLocalRectForCaret(
            TextPosition(offset: origen.indexOf('[[Destino]]')),
          )
          .topLeft,
    );
    expect(caret.dy, inInclusiveRange(0, 900));
    expect(p.takeException(), isNull);
  });

  testWidgets('Desde la búsqueda lateral, la nota se abre en la coincidencia', (
    p,
  ) async {
    p.view.devicePixelRatio = 1;
    p.view.physicalSize = const Size(1400, 900);
    addTearDown(p.view.reset);
    GestorIdiomas.instancia.actual = 'es';
    final relleno = List.generate(60, (i) => 'Párrafo $i.').join('\n\n');
    final contenido = '$relleno\n\nLa canción del final.';
    final c = ControladorBoveda(
      RepositorioMemoria()
        ..guardada = Boveda(
          notas: [
            Nota(
              id: 'larga',
              titulo: 'Larga',
              contenido: contenido,
              creadaEl: DateTime(2026),
              modificadaEl: DateTime(2026),
            ),
            Nota(
              id: 'otra',
              titulo: 'Otra',
              contenido: 'Nada.',
              creadaEl: DateTime(2026),
              modificadaEl: DateTime(2026),
            ),
          ],
          idSeleccionada: 'otra',
        ),
    );
    await c.inicializar();
    addTearDown(c.dispose);
    await p.pumpWidget(AplicacionNotekat(controller: c));
    await p.pumpAndSettle();
    c.cambiarBusqueda('CANCION');
    await p.pumpAndSettle();
    await p.tap(find.text('Larga').first);
    await p.pumpAndSettle();
    expect(c.notaSeleccionada!.id, 'larga');
    final campo = p.state<EditableTextState>(find.byType(EditableText).last);
    expect(
      campo.textEditingValue.selection.baseOffset,
      contenido.indexOf('canción'),
    );
    expect(p.takeException(), isNull);
  });
}
