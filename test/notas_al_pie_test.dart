// ignore_for_file: deprecated_member_use
import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/aplicacion_notekat.dart';
import 'package:notekat/dominio/boveda.dart';
import 'package:notekat/dominio/formatos_markdown.dart';
import 'package:notekat/dominio/nota.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';
import 'package:notekat/interfaz/componentes/lectura_markdown.dart';
import 'package:notekat/plugins/plugin_exportacion.dart';

import 'soporte/repositorio_memoria.dart';

Nota nota(String id, String contenido) => Nota(
  id: id,
  titulo: 'Con notas',
  contenido: contenido,
  creadaEl: DateTime(2026),
  modificadaEl: DateTime(2026),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GestorIdiomas.instancia.cargar());

  test('Cada enlace de una nota al pie encuentra el de enfrente', () {
    final enlaces = {
      '#fn-1': ['llamada 1', 'llamada 1 otra vez'],
      '#fnref-1': ['vuelta 1'],
      '#fn-a-2': ['llamada a-2'],
      '#fnref-a-2': ['vuelta a-2'],
    };
    expect(NotasAlPie.destino('#fn-1', enlaces), 'vuelta 1');
    expect(NotasAlPie.destino('#fnref-1', enlaces), 'llamada 1');
    expect(NotasAlPie.destino('#fnref-1-2', enlaces), 'llamada 1 otra vez');
    // Una etiqueta con guion no se confunde con una segunda llamada.
    expect(NotasAlPie.destino('#fnref-a-2', enlaces), 'llamada a-2');
    expect(NotasAlPie.destino('#fn-x', enlaces), isNull);
    expect(NotasAlPie.esEnlace('#fn-1'), isTrue);
    expect(NotasAlPie.esEnlace('https://x.es/#fn-1'), isFalse);
  });

  test('El HTML conserva el superíndice, la lista y los saltos', () async {
    final html = utf8.decode(
      (await const PluginExportacion().exportar([
        nota('n1', 'Una[^1] y otra[^1].\n\n[^1]: La nota.'),
        nota('n2', 'Dos[^1].\n\n[^1]: Otra nota.'),
      ], FormatoExportacion.html)).bytes,
    );
    expect(
      html,
      contains('Una<sup><a href="#n1-fn-1" id="n1-fnref-1">1</a></sup>'),
    );
    expect(html, contains('<section class="notas-pie"><ol><li id="n1-fn-1">'));
    expect(html, contains('<a href="#n1-fnref-1-2">↩<sup>2</sup></a>'));
    // Las de otra nota del mismo archivo no se cruzan.
    expect(html, contains('<li id="n2-fn-1">'));
  });

  test('El PDF se genera con notas al pie', () async {
    final archivo = await const PluginExportacion().exportar([
      nota('n', 'Una[^1].\n\n[^1]: La nota.'),
    ], FormatoExportacion.pdf);
    expect(ascii.decode(archivo.bytes.take(5).toList()), '%PDF-');
  });

  testWidgets('En la lectura, la llamada lleva a la nota y la flecha vuelve', (
    p,
  ) async {
    p.view.devicePixelRatio = 1;
    p.view.physicalSize = const Size(1400, 900);
    addTearDown(p.view.reset);
    GestorIdiomas.instancia.actual = 'es';
    final relleno = List.generate(80, (i) => 'Párrafo $i.').join('\n\n');
    final c = ControladorBoveda(
      RepositorioMemoria()
        ..guardada = Boveda(
          notas: [
            nota('n', 'Arriba con nota[^1].\n\n$relleno\n\n[^1]: Al pie.'),
          ],
          idSeleccionada: 'n',
        ),
    );
    await c.inicializar();
    addTearDown(c.dispose);
    c.cambiarModoEditor(ModoEditor.leer);
    await p.pumpWidget(AplicacionNotekat(controller: c));
    await p.pumpAndSettle();

    final lectura = find.byType(CuerpoLectura);
    Finder parrafo(String texto) => find.descendant(
      of: lectura,
      matching: find.textContaining(texto, findRichText: true),
    );
    bool aLaVista(String texto) {
      final arriba = p.getTopLeft(parrafo(texto)).dy;
      return arriba >= 0 && arriba < 900;
    }

    /// Pulsa el enlace cuyo texto es [texto] dentro del párrafo de [en].
    Future<void> pulsar(String en, String texto) async {
      final caja = p.renderObject<RenderParagraph>(parrafo(en).first);
      TapGestureRecognizer? gesto;
      caja.text.visitChildren((tramo) {
        if (tramo is TextSpan &&
            tramo.text == texto &&
            tramo.recognizer is TapGestureRecognizer) {
          gesto = tramo.recognizer! as TapGestureRecognizer;
        }
        return gesto == null;
      });
      gesto!.onTap!();
      await p.pumpAndSettle();
    }

    expect(aLaVista('Arriba con nota'), isTrue);
    expect(aLaVista('Al pie.'), isFalse);
    await pulsar('Arriba con nota', '1');
    expect(aLaVista('Al pie.'), isTrue);
    expect(aLaVista('Arriba con nota'), isFalse);
    await pulsar('Al pie.', '↩');
    expect(aLaVista('Arriba con nota'), isTrue);
    expect(
      find.text(
        'Este enlace no se puede abrir. Usa [[Título]] para enlazar una nota.',
      ),
      findsNothing,
    );
  });
}
