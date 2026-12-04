// ignore_for_file: deprecated_member_use
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/aplicacion_notekat.dart';
import 'package:notekat/dominio/adjunto.dart';
import 'package:notekat/dominio/boveda.dart';
import 'package:notekat/dominio/nota.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';

import 'soporte/repositorio_memoria.dart';
import 'soporte/selector_archivos_memoria.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GestorIdiomas.instancia.cargar());
  late SelectorArchivosMemoria selector;
  final imagen = Adjunto.crear(
    'foto.png',
    base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
    ),
  );

  Future<ControladorBoveda> preparar(WidgetTester probador) async {
    probador.view.devicePixelRatio = 1;
    probador.view.physicalSize = const Size(1440, 1000);
    addTearDown(probador.view.resetPhysicalSize);
    addTearDown(probador.view.resetDevicePixelRatio);
    GestorIdiomas.instancia.actual = 'es';
    final anterior = FilePickerPlatform.instance;
    selector = SelectorArchivosMemoria();
    FilePickerPlatform.instance = selector;
    addTearDown(() => FilePickerPlatform.instance = anterior);
    final repositorio = RepositorioMemoria()
      ..guardada = Boveda(
        notas: [
          for (final (indice, id) in ['uno', 'dos', 'tres'].indexed)
            Nota(
              id: id,
              titulo: 'Nota $id',
              contenido: id == 'uno'
                  ? 'Con imagen\n\n${imagen.markdown}'
                  : 'Contenido $id',
              creadaEl: DateTime(2026),
              modificadaEl: DateTime(2026, 1, indice + 1),
            ),
        ],
        adjuntos: [imagen],
        idSeleccionada: 'tres',
      );
    final controlador = ControladorBoveda(repositorio);
    await controlador.inicializar();
    addTearDown(controlador.dispose);
    await probador.pumpWidget(AplicacionNotekat(controller: controlador));
    await probador.pumpAndSettle();
    return controlador;
  }

  Future<void> abrir(WidgetTester probador, String id) async {
    await probador.tap(
      find.byKey(ValueKey('nota-$id')),
      buttons: kSecondaryMouseButton,
      kind: PointerDeviceKind.mouse,
    );
    await probador.pumpAndSettle();
  }

  Future<void> elegir(WidgetTester probador, String texto) async {
    final accion = find.widgetWithText(MenuItemButton, texto);
    await probador.tap(
      accion.evaluate().isNotEmpty ? accion.first : find.text(texto).last,
    );
    await probador.pumpAndSettle();
  }

  testWidgets('El menú dice qué archivo saldrá con adjuntos', (probador) async {
    await preparar(probador);
    await abrir(probador, 'uno');
    await elegir(probador, 'Exportar a…');
    for (final etiqueta in [
      'Markdown (ZIP con adjuntos)',
      'HTML (ZIP con adjuntos)',
      // La imagen va dentro del PDF: no hace falta ZIP.
      'PDF',
      'ODS (ZIP con adjuntos)',
    ]) {
      expect(find.widgetWithText(MenuItemButton, etiqueta), findsOneWidget);
    }
    await elegir(probador, 'HTML (ZIP con adjuntos)');
    expect(selector.archivos.single.nombre, 'Nota uno.zip');
    expect(selector.archivos.single.tipo, 'application/zip');
    await abrir(probador, 'uno');
    await elegir(probador, 'Exportar a…');
    await elegir(probador, 'PDF');
    expect(selector.archivos.last.nombre, 'Nota uno.pdf');
    expect(selector.archivos.last.tipo, 'application/pdf');

    // Sin adjuntos, cada formato es su propio archivo.
    await abrir(probador, 'dos');
    await elegir(probador, 'Exportar a…');
    for (final formato in ['Markdown', 'HTML', 'PDF', 'ODS']) {
      expect(find.widgetWithText(MenuItemButton, formato), findsOneWidget);
    }
    expect(probador.takeException(), isNull);
  });

  testWidgets('Cancelar o fallar al exportar conserva la selección', (
    probador,
  ) async {
    final controlador = await preparar(probador);
    for (final id in ['dos', 'tres']) {
      await probador.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await probador.tap(find.byKey(ValueKey('nota-$id')));
      await probador.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await probador.pumpAndSettle();
    }
    List<String> marcadas() =>
        controlador.notasMarcadas.map((nota) => nota.id).toList();
    expect(marcadas(), unorderedEquals(['dos', 'tres']));
    Future<void> exportar() async {
      await abrir(probador, 'dos');
      await elegir(probador, 'Exportar a…');
      await elegir(probador, 'Markdown (ZIP)');
    }

    selector.cancelar = true;
    await exportar();
    expect(find.text('Exportación completada.'), findsNothing);
    expect(marcadas(), unorderedEquals(['dos', 'tres']));

    selector
      ..cancelar = false
      ..fallar = true;
    await exportar();
    expect(find.textContaining('No se ha podido exportar.'), findsOneWidget);
    expect(marcadas(), unorderedEquals(['dos', 'tres']));

    // Se puede reintentar con la misma selección.
    selector.fallar = false;
    await exportar();
    expect(selector.archivos.single.nombre, 'Notekat.zip');
    expect(marcadas(), unorderedEquals(['dos', 'tres']));
    expect(probador.takeException(), isNull);
  });
}
