// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/aplicacion_notekat.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';

import 'soporte/repositorio_memoria.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GestorIdiomas.instancia.cargar());

  Future<ControladorBoveda> preparar(WidgetTester p) async {
    p.view.devicePixelRatio = 1;
    p.view.physicalSize = const Size(390, 844);
    addTearDown(p.view.reset);
    GestorIdiomas.instancia.actual = 'es';
    final c = ControladorBoveda(RepositorioMemoria());
    await c.inicializar();
    addTearDown(c.dispose);
    await p.pumpWidget(AplicacionNotekat(controller: c));
    await p.pumpAndSettle();
    return c;
  }

  testWidgets('En una bóveda nueva, empezar está a la vista antes de la '
      'bienvenida', (p) async {
    final c = await preparar(p);
    expect(c.notaSeleccionada!.id, 'welcome');
    final crear = find.text('Crear mi primera nota');
    final ejemplos = find.text('Ver ejemplos');
    expect(crear.hitTestable(), findsOneWidget);
    expect(ejemplos.hitTestable(), findsOneWidget);
    // Por encima del texto de bienvenida.
    expect(
      p.getTopLeft(crear).dy,
      lessThan(p.getTopLeft(find.byKey(const Key('primeros-pasos'))).dy + 80),
    );

    await p.tap(crear);
    await p.pumpAndSettle();
    expect(c.notaSeleccionada!.id, isNot('welcome'));
    expect(find.byKey(const Key('primeros-pasos')), findsNothing);
    // Lista para escribir: lo tecleado va al cuerpo.
    final campo = p.state<EditableTextState>(find.byType(EditableText).last);
    expect(campo.widget.focusNode.hasFocus, isTrue);
    expect(p.takeException(), isNull);
  });

  testWidgets('«Ver ejemplos» enseña las notas de ejemplo', (p) async {
    final c = await preparar(p);
    await p.tap(find.text('Ver ejemplos'));
    await p.pumpAndSettle();
    expect(c.carpeta, c.notaPorId('welcome')!.carpeta);
    expect(find.byType(Drawer), findsOneWidget);
    expect(p.takeException(), isNull);
  });

  testWidgets('Con el dedo, el botón de Editar y Leer mide al menos '
      '48 × 48', (p) async {
    final c = await preparar(p);
    final editar = find.byKey(const ValueKey('modo-editar'));
    final leer = find.byKey(const ValueKey('modo-leer'));
    // Un solo botón, que ofrece el otro modo. Vale tocarlo por el borde.
    for (final (boton, modo) in [
      (editar, ModoEditor.editar),
      (leer, ModoEditor.leer),
    ]) {
      final tamano = p.getSize(boton);
      expect(tamano.width, greaterThanOrEqualTo(48));
      expect(tamano.height, greaterThanOrEqualTo(48));
      await p.tapAt(p.getTopLeft(boton) + const Offset(3, 3));
      await p.pumpAndSettle();
      expect(c.modoEditor, modo);
    }
    expect(p.takeException(), isNull);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));
}
